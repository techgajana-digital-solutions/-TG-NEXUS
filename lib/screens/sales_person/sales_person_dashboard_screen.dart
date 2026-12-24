import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/models/meeting_model.dart';
import 'package:tg_nexus/models/todo_model.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class SalesPersonDashboardScreen extends ConsumerWidget {
  const SalesPersonDashboardScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leadsAsync = ref.watch(crmLeadsStreamProvider);
    final meetingsAsync = ref.watch(meetingsStreamProvider);
    final todosAsync = ref.watch(todosStreamProvider);

    if (leadsAsync.isLoading || meetingsAsync.isLoading || todosAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (leadsAsync.hasError || meetingsAsync.hasError || todosAsync.hasError) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load Sales Person Dashboard',
        message:
            '${leadsAsync.error ?? meetingsAsync.error ?? todosAsync.error}',
      );
    }

    final leads = leadsAsync.value ?? const <CrmLead>[];
    final meetings = meetingsAsync.value ?? const <MeetingRecord>[];
    final todos = todosAsync.value ?? const <TodoRecord>[];

    final totalLeads = leads.length;
    final newLeads =
        leads.where((l) => l.leadStatus == CrmLeadStatus.newLead).length;
    final followUpLeads = leads
        .where(
          (l) =>
              l.leadStatus == CrmLeadStatus.contacted ||
              l.leadStatus == CrmLeadStatus.qualified ||
              l.leadStatus == CrmLeadStatus.proposal ||
              l.leadStatus == CrmLeadStatus.negotiation,
        )
        .length;
    final convertedLeads =
        leads.where((l) => l.leadStatus == CrmLeadStatus.converted).length;
    final pendingLeads = leads
        .where(
          (l) => !l.isLost && l.leadStatus != CrmLeadStatus.converted,
        )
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
                        : 'S',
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
                StatusBadge(
                  label: '${meetings.where((m) => m.status == MeetingStatus.scheduled).length} Scheduled Meetings',
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                StatusBadge(
                  label: '${todos.where((t) => !t.isCompleted).length} Open Tasks',
                  color: AppTheme.warning,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1050
                  ? 5
                  : constraints.maxWidth >= 650
                      ? 3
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
                      value: '$totalLeads',
                      icon: Icons.leaderboard_rounded,
                      accentColor: AppTheme.primary,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'New Leads',
                      value: '$newLeads',
                      icon: Icons.fiber_new_rounded,
                      accentColor: const Color(0xFF2563EB),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Follow-Up Leads',
                      value: '$followUpLeads',
                      icon: Icons.phone_callback_rounded,
                      accentColor: const Color(0xFF7C3AED),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Converted Leads',
                      value: '$convertedLeads',
                      icon: Icons.verified_rounded,
                      accentColor: AppTheme.success,
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: StatCard(
                      title: 'Pending Leads',
                      value: '$pendingLeads',
                      icon: Icons.hourglass_top_rounded,
                      accentColor: AppTheme.warning,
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
                  'Recent Lead Activities',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                if (leads.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'No leads assigned or created yet.',
                        style: TextStyle(color: AppTheme.textMuted),
                      ),
                    ),
                  )
                else
                  for (final l in leads.take(6))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            l.leadStatus.color.withValues(alpha: 0.12),
                        child: Icon(
                          Icons.person_outline_rounded,
                          color: l.leadStatus.color,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        l.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${l.phone} • Stage: ${l.stageName}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          StatusBadge(
                            label: l.isLost ? 'Lost' : l.leadStatus.label,
                            color: l.isLost
                                ? AppTheme.danger
                                : l.leadStatus.color,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l.updatedAt != null
                                ? AppFormatters.date(l.updatedAt!)
                                : '',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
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
