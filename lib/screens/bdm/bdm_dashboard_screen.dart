import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class BdmDashboardScreen extends ConsumerWidget {
  const BdmDashboardScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadsAsync = ref.watch(crmLeadsStreamProvider);
    final invoicesAsync = ref.watch(invoicesStreamProvider);
    final quotationsAsync = ref.watch(quotationsStreamProvider);
    final projectsAsync = ref.watch(projectsStreamProvider);
    final reqsAsync = ref.watch(requirementsStreamProvider);

    if (leadsAsync.isLoading ||
        invoicesAsync.isLoading ||
        quotationsAsync.isLoading ||
        projectsAsync.isLoading ||
        reqsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (leadsAsync.hasError ||
        invoicesAsync.hasError ||
        quotationsAsync.hasError ||
        projectsAsync.hasError ||
        reqsAsync.hasError) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load BDM Dashboard',
        message: '${leadsAsync.error ?? invoicesAsync.error ?? projectsAsync.error}',
      );
    }

    final leads = leadsAsync.value ?? const <CrmLead>[];
    final invoices = invoicesAsync.value ?? const <InvoiceRecord>[];
    final quotations = quotationsAsync.value ?? const <QuotationRecord>[];
    final projects = projectsAsync.value ?? const <ProjectRecord>[];
    final requirements = reqsAsync.value ?? const <RequirementRecord>[];

    final salesPersonLeads =
        leads.where((l) => l.createdBy != currentUser.uid).length;
    final assignedByBdmLeads = leads.where(
      (l) =>
          l.createdBy == currentUser.uid &&
          l.assignedTo.isNotEmpty &&
          l.assignedTo != currentUser.uid,
    );
    final assignedLeads = assignedByBdmLeads.length;
    final assignedConvertedLeads = assignedByBdmLeads
        .where((l) => l.leadStatus == CrmLeadStatus.converted)
        .length;
    final advancedLeadsList = leads
        .where((l) =>
            !l.isLost &&
            (l.stageName.trim().toLowerCase() == 'advanced' ||
                l.stageName.trim().toLowerCase() == 'advance'))
        .toList();
    final completedLeadsList = leads
        .where((l) =>
            !l.isLost && l.stageName.trim().toLowerCase() == 'completed')
        .toList();
    final totalAdvanceCollected = advancedLeadsList.fold<double>(
      0.0,
      (sum, l) => sum + l.advanceAmount,
    );
    final totalCompletedRevenue = completedLeadsList.fold<double>(
      0.0,
      (sum, l) => sum + l.expectedRevenue,
    );
    final pendingReqs = requirements
        .where((r) =>
            r.status == RequirementStatus.submittedToPm ||
            r.status == RequirementStatus.inReview)
        .length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.cardShadow,
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor:
                      currentUser.role.color.withValues(alpha: 0.14),
                  child: Text(
                    currentUser.name.isNotEmpty
                        ? currentUser.name[0].toUpperCase()
                        : 'B',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: currentUser.role.color,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome, ${currentUser.name}',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      Text(
                        '${currentUser.role.label} • ${currentUser.email}',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1100
                  ? 4
                  : constraints.maxWidth >= 650
                      ? 2
                      : 1;
              final w = (constraints.maxWidth - (16 * (cols - 1))) / cols;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Total Leads',
                      value: '${leads.length}',
                      icon: Icons.leaderboard_rounded,
                      subtitle: '$salesPersonLeads from Sales Persons',
                      accentColor: AppTheme.primary,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Assigned Leads',
                      value: '$assignedLeads',
                      icon: Icons.assignment_ind_rounded,
                      subtitle: '$assignedConvertedLeads converted',
                      accentColor: AppTheme.success,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Advanced Leads',
                      value: '${advancedLeadsList.length}',
                      icon: Icons.payments_outlined,
                      subtitle:
                          '${AppFormatters.currency(totalAdvanceCollected)} advance',
                      accentColor: const Color(0xFF0D9488),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Completed Leads',
                      value: '${completedLeadsList.length}',
                      icon: Icons.task_alt_rounded,
                      subtitle:
                          '${AppFormatters.currency(totalCompletedRevenue)} value',
                      accentColor: const Color(0xFF059669),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Pending Requirements',
                      value: '$pendingReqs',
                      icon: Icons.description_rounded,
                      subtitle: '${requirements.length} total requirements',
                      accentColor: AppTheme.warning,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Projects',
                      value: '${projects.length}',
                      icon: Icons.folder_copy_rounded,
                      subtitle: 'Active & planned',
                      accentColor: const Color(0xFF0284C7),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Invoices',
                      value: '${invoices.length}',
                      icon: Icons.receipt_long_rounded,
                      subtitle: AppFormatters.currency(
                        invoices.fold<double>(0, (t, i) => t + i.total),
                      ),
                      accentColor: const Color(0xFF7C3AED),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Quotations',
                      value: '${quotations.length}',
                      icon: Icons.request_quote_rounded,
                      subtitle: AppFormatters.currency(
                        quotations.fold<double>(0, (t, q) => t + q.total),
                      ),
                      accentColor: const Color(0xFF0D9488),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          Container(
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.cardShadow,
            ),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Recent CRM & Requirement Activity',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                if (leads.isEmpty && requirements.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No recent records in Firestore yet.',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    ),
                  )
                else ...[
                  for (final l in leads.take(5))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.person_pin_circle_outlined,
                        color: AppTheme.primary,
                      ),
                      title: Text(
                        'Lead: ${l.name}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'Owner: ${l.assignedToName} • Stage: ${l.stageName}',
                      ),
                      trailing: StatusBadge(
                        label: l.isLost ? 'Lost' : l.leadStatus.label,
                        color:
                            l.isLost ? AppTheme.danger : l.leadStatus.color,
                      ),
                    ),
                  for (final r in requirements.take(3))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.description_outlined,
                        color: AppTheme.warning,
                      ),
                      title: Text(
                        'Requirement: ${r.title}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text('Client: ${r.clientName}'),
                      trailing: StatusBadge(
                        label: r.status.label,
                        color: r.status.color,
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
