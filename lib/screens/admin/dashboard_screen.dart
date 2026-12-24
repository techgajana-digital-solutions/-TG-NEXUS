import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:tg_nexus/core/constants/expense_categories.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/models/expense_record.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/expense_service.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/stat_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(usersStreamProvider);
    final expensesAsync = ref.watch(expensesStreamProvider);
    final invoicesAsync = ref.watch(invoicesStreamProvider);
    final leadsAsync = ref.watch(crmLeadsStreamProvider);

    if (usersAsync.isLoading || expensesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (usersAsync.hasError || expensesAsync.hasError) {
      final err = usersAsync.error ?? expensesAsync.error;
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load Dashboard',
        message: 'Firestore error: $err',
      );
    }

    final users = usersAsync.value ?? const <AppUser>[];
    final expenses = expensesAsync.value ?? const <ExpenseRecord>[];
    final invoices = invoicesAsync.value ?? const <InvoiceRecord>[];
    final leads = leadsAsync.value ?? const <CrmLead>[];

    final totalUsers = users.length;
    final activeUsers = users.where((u) => u.isActive).length;
    final inactiveUsers = users.where((u) => !u.isActive).length;
    final overallExpenses = ExpenseService.calculateOverallTotal(expenses);
    final categoryTotals = ExpenseService.calculateCategoryTotals(expenses);

    final invoiceRevenue = invoices.fold<double>(0.0, (s, i) => s + i.total);
    final crmCollectedRevenue = leads.fold<double>(
      0.0,
      (s, l) => s + l.advanceAmount + l.balanceAmount,
    );
    final totalRevenue = invoiceRevenue + crmCollectedRevenue;

    final roleCounts = {
      for (final role in UserRole.values)
        role: users.where((u) => u.role == role).length,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1150
                  ? 5
                  : constraints.maxWidth >= 700
                      ? 3
                      : 1;
              final cardWidth =
                  (constraints.maxWidth - (16 * (cols - 1))) / cols;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Total Revenue',
                      value: AppFormatters.currency(totalRevenue),
                      icon: Icons.trending_up_rounded,
                      subtitle:
                          '${invoices.length} invoices • ${leads.where((l) => l.advanceAmount > 0 || l.balanceAmount > 0).length} paid leads',
                      accentColor: AppTheme.success,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Total Expenses',
                      value: AppFormatters.currency(overallExpenses),
                      icon: Icons.account_balance_wallet_rounded,
                      subtitle: '${expenses.length} recorded entries',
                      accentColor: const Color(0xFF0284C7),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Total Users',
                      value: '$totalUsers',
                      icon: Icons.people_alt_rounded,
                      subtitle: 'Across 7 roles',
                      accentColor: AppTheme.primary,
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Active Users',
                      value: '$activeUsers',
                      icon: Icons.verified_user_rounded,
                      subtitle: 'Enabled accounts',
                      accentColor: const Color(0xFF0D9488),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Inactive Users',
                      value: '$inactiveUsers',
                      icon: Icons.person_off_rounded,
                      subtitle: 'Deactivated accounts',
                      accentColor: AppTheme.warning,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          _RevenueExpenseChartCard(
            invoices: invoices,
            leads: leads,
            expenses: expenses,
            invoiceRevenue: invoiceRevenue,
            crmCollectedRevenue: crmCollectedRevenue,
            totalRevenue: totalRevenue,
            totalExpenses: overallExpenses,
          ),
          const SizedBox(height: 22),
          LayoutBuilder(
            builder: (context, constraints) {
              final sideBySide = constraints.maxWidth >= 900;
              final roleBreakdown = _RoleBreakdownCard(
                totalUsers: totalUsers,
                roleCounts: roleCounts,
              );
              final expenseSummary = _ExpenseSummaryCard(
                overallTotal: overallExpenses,
                categoryTotals: categoryTotals,
                expenseCount: expenses.length,
              );

              if (sideBySide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: roleBreakdown),
                    const SizedBox(width: 20),
                    Expanded(flex: 2, child: expenseSummary),
                  ],
                );
              }
              return Column(
                children: [
                  roleBreakdown,
                  const SizedBox(height: 20),
                  expenseSummary,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _RoleBreakdownCard extends StatelessWidget {
  const _RoleBreakdownCard({
    required this.totalUsers,
    required this.roleCounts,
  });

  final int totalUsers;
  final Map<UserRole, int> roleCounts;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Users by Role',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Live distribution across all 7 TG NEXUS roles',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceSubtle,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Text(
                  '$totalUsers total',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (totalUsers == 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(
                child: Text(
                  'No users found in Firestore yet.',
                  style: TextStyle(color: AppTheme.textMuted),
                ),
              ),
            )
          else
            for (final role in UserRole.values) ...[
              _RoleRow(
                role: role,
                count: roleCounts[role] ?? 0,
                total: totalUsers,
              ),
              const SizedBox(height: 14),
            ],
        ],
      ),
    );
  }
}

class _RoleRow extends StatelessWidget {
  const _RoleRow({
    required this.role,
    required this.count,
    required this.total,
  });

  final UserRole role;
  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    final ratio = total > 0 ? count / total : 0.0;
    final pct = (ratio * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: role.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                role.label,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
            Text(
              '$count ($pct%)',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: ratio,
            minHeight: 7,
            backgroundColor: AppTheme.background,
            valueColor: AlwaysStoppedAnimation<Color>(role.color),
          ),
        ),
      ],
    );
  }
}

class _ExpenseSummaryCard extends StatelessWidget {
  const _ExpenseSummaryCard({
    required this.overallTotal,
    required this.categoryTotals,
    required this.expenseCount,
  });

  final double overallTotal;
  final Map<ExpenseCategory, double> categoryTotals;
  final int expenseCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Expense Summary',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '$expenseCount total records in My Expense',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 20),
          for (final category in ExpenseCategory.values) ...[
            Builder(
              builder: (context) {
                final catAmount = categoryTotals[category] ?? 0.0;
                final share = overallTotal > 0
                    ? ((catAmount / overallTotal) * 100).round()
                    : 0;
                return Container(
                  padding: const EdgeInsets.all(13),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: category.color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child:
                            Icon(category.icon, color: category.color, size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              category.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            Text(
                              '$share% of total',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        AppFormatters.currency(catAmount),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Overall Total',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                Text(
                  AppFormatters.currency(overallTotal),
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthlyBarPoint {
  const _MonthlyBarPoint({
    required this.label,
    required this.revenue,
    required this.expense,
  });

  final String label;
  final double revenue;
  final double expense;
}

class _RevenueExpenseChartCard extends StatelessWidget {
  const _RevenueExpenseChartCard({
    required this.invoices,
    required this.leads,
    required this.expenses,
    required this.invoiceRevenue,
    required this.crmCollectedRevenue,
    required this.totalRevenue,
    required this.totalExpenses,
  });

  final List<InvoiceRecord> invoices;
  final List<CrmLead> leads;
  final List<ExpenseRecord> expenses;
  final double invoiceRevenue;
  final double crmCollectedRevenue;
  final double totalRevenue;
  final double totalExpenses;

  List<_MonthlyBarPoint> _buildMonthlySeries() {
    final now = DateTime.now();
    final fmt = DateFormat('MMM yy');
    final points = <_MonthlyBarPoint>[];
    for (var offset = 5; offset >= 0; offset--) {
      final month = DateTime(now.year, now.month - offset, 1);
      var rev = 0.0;
      for (final inv in invoices) {
        final d = inv.createdAt ?? DateTime.now();
        if (d.year == month.year && d.month == month.month) {
          rev += inv.total;
        }
      }
      for (final l in leads) {
        final d = l.updatedAt ?? l.createdAt;
        if (d != null && d.year == month.year && d.month == month.month) {
          rev += l.advanceAmount + l.balanceAmount;
        }
      }
      var exp = 0.0;
      for (final e in expenses) {
        if (e.date.year == month.year && e.date.month == month.month) {
          exp += e.amount;
        }
      }
      points.add(
        _MonthlyBarPoint(
          label: fmt.format(month),
          revenue: rev,
          expense: exp,
        ),
      );
    }
    return points;
  }

  @override
  Widget build(BuildContext context) {
    final series = _buildMonthlySeries();
    final net = totalRevenue - totalExpenses;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Revenue & Expense Overview (Last 6 Months)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Live monthly comparison from Firestore invoices, CRM payments & expenses',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 16,
                runSpacing: 8,
                children: [
                  _legendItem('Revenue', AppTheme.success),
                  _legendItem('Expenses', const Color(0xFF0284C7)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: net >= 0
                          ? AppTheme.success.withValues(alpha: 0.1)
                          : AppTheme.danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Net: ${AppFormatters.currency(net)}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: net >= 0 ? AppTheme.success : AppTheme.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 220,
            width: double.infinity,
            child: CustomPaint(
              painter: _RevenueExpenseBarChartPainter(series: series),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              _miniMetric(
                'Invoice Revenue',
                AppFormatters.currency(invoiceRevenue),
                AppTheme.success,
              ),
              _miniMetric(
                'CRM Payments Collected',
                AppFormatters.currency(crmCollectedRevenue),
                const Color(0xFF0D9488),
              ),
              _miniMetric(
                'Total Expenses',
                AppFormatters.currency(totalExpenses),
                const Color(0xFF0284C7),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _miniMetric(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceSubtle,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(
            '$label: ',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _RevenueExpenseBarChartPainter extends CustomPainter {
  _RevenueExpenseBarChartPainter({required this.series});

  final List<_MonthlyBarPoint> series;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty) return;

    const leftPad = 64.0;
    const rightPad = 16.0;
    const topPad = 18.0;
    const bottomPad = 28.0;

    final chartWidth = size.width - leftPad - rightPad;
    final chartHeight = size.height - topPad - bottomPad;
    if (chartWidth <= 0 || chartHeight <= 0) return;

    var maxVal = 0.0;
    for (final p in series) {
      maxVal = math.max(maxVal, math.max(p.revenue, p.expense));
    }
    if (maxVal <= 0) maxVal = 1000.0;

    final gridPaint = Paint()
      ..color = AppTheme.border
      ..strokeWidth = 1;

    final labelStyle = const TextStyle(
      fontSize: 11,
      color: AppTheme.textMuted,
    );

    const gridSteps = 4;
    for (var i = 0; i <= gridSteps; i++) {
      final y = topPad + chartHeight - (chartHeight * (i / gridSteps));
      canvas.drawLine(
        Offset(leftPad, y),
        Offset(size.width - rightPad, y),
        gridPaint,
      );
      final val = maxVal * (i / gridSteps);
      final tp = TextPainter(
        text: TextSpan(
          text: val >= 1000
              ? '₹${(val / 1000).toStringAsFixed(val % 1000 == 0 ? 0 : 1)}k'
              : '₹${val.toStringAsFixed(0)}',
          style: labelStyle,
        ),
        textDirection: TextDirection.ltr,
      );
      tp.layout(maxWidth: leftPad - 8);
      tp.paint(canvas, Offset(leftPad - tp.width - 8, y - tp.height / 2));
    }

    final groupWidth = chartWidth / series.length;
    final barWidth = math.min(26.0, groupWidth * 0.28);
    const barGap = 6.0;

    final revPaint = Paint()..color = AppTheme.success;
    final expPaint = Paint()..color = const Color(0xFF0284C7);

    for (var i = 0; i < series.length; i++) {
      final p = series[i];
      final centerX = leftPad + groupWidth * (i + 0.5);

      final revH = (p.revenue / maxVal) * chartHeight;
      final expH = (p.expense / maxVal) * chartHeight;

      final revRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          centerX - barWidth - barGap / 2,
          topPad + chartHeight - revH,
          barWidth,
          revH,
        ),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );
      final expRect = RRect.fromRectAndCorners(
        Rect.fromLTWH(
          centerX + barGap / 2,
          topPad + chartHeight - expH,
          barWidth,
          expH,
        ),
        topLeft: const Radius.circular(5),
        topRight: const Radius.circular(5),
      );

      if (revH > 0) canvas.drawRRect(revRect, revPaint);
      if (expH > 0) canvas.drawRRect(expRect, expPaint);

      final monthTp = TextPainter(
        text: TextSpan(text: p.label, style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      monthTp.paint(
        canvas,
        Offset(centerX - monthTp.width / 2, topPad + chartHeight + 8),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RevenueExpenseBarChartPainter oldDelegate) =>
      oldDelegate.series != series;
}
