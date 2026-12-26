import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class PmDashboardScreen extends ConsumerWidget {
  const PmDashboardScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(projectsStreamProvider);
    final reqsAsync = ref.watch(requirementsStreamProvider);
    final modulesAsync = ref.watch(projectModulesStreamProvider);

    if (projectsAsync.isLoading ||
        reqsAsync.isLoading ||
        modulesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final projects = projectsAsync.value ?? const <ProjectRecord>[];
    final reqs = reqsAsync.value ?? const <RequirementRecord>[];
    final modules = modulesAsync.value ?? const <ProjectModuleRecord>[];

    final totalProjects = projects.length;
    final activeProjects = projects
        .where((p) => p.status == ProjectStatus.inProgress)
        .length;
    final completedProjects = projects
        .where((p) => p.status == ProjectStatus.completed)
        .length;
    final pendingProjects = projects
        .where(
          (p) =>
              p.status == ProjectStatus.planning ||
              p.status == ProjectStatus.onHold,
        )
        .length;

    final assignedModulesCount = modules.length;
    final awaitingCompletionCount = modules
        .where(
          (m) =>
              m.status == ProjectModuleStatus.assigned ||
              m.status == ProjectModuleStatus.inProgress,
        )
        .length;
    final pendingReviewCount = modules
        .where((m) => m.status == ProjectModuleStatus.submitted)
        .length;
    final correctionsCount = modules
        .where((m) => m.status == ProjectModuleStatus.correctionNeeded)
        .length;

    final recentActivities = <_ActivityItem>[];
    for (final p in projects) {
      for (final h in p.activityHistory) {
        recentActivities.add(
          _ActivityItem(
            title: '${p.name}: ${h.action}',
            subtitle: '${h.actorName} (${h.actorRole})',
            timestamp: h.timestamp,
            color: p.status.color,
            icon: Icons.folder_copy_outlined,
          ),
        );
      }
    }
    for (final r in reqs) {
      for (final h in r.history) {
        recentActivities.add(
          _ActivityItem(
            title: '${r.title}: ${h.action}',
            subtitle: '${h.actorName} (${h.actorRole})',
            timestamp: h.timestamp,
            color: r.status.color,
            icon: Icons.description_outlined,
          ),
        );
      }
    }
    recentActivities.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final topActivities = recentActivities.take(12).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header banner with PM identity
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.cardShadow,
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor:
                      currentUser.role.color.withValues(alpha: 0.14),
                  child: Text(
                    currentUser.name.isNotEmpty
                        ? currentUser.name[0].toUpperCase()
                        : 'P',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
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
                        'Welcome back, ${currentUser.name}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${currentUser.email} • Live Firestore Project & Module Overview',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusBadge(
                  label: currentUser.role.label,
                  color: currentUser.role.color,
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // KPI Grid
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 1100
                  ? 4
                  : constraints.maxWidth >= 720
                      ? 2
                      : 1;
              const spacing = 14.0;
              final cardWidth =
                  (constraints.maxWidth - (cols - 1) * spacing) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Total Projects',
                      value: '$totalProjects',
                      icon: Icons.folder_copy_rounded,
                      accentColor: AppTheme.primary,
                      subtitle: '$activeProjects active • $completedProjects completed • $pendingProjects pending',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Requirements Received',
                      value: '${reqs.length}',
                      icon: Icons.description_rounded,
                      accentColor: const Color(0xFF2563EB),
                      subtitle: 'Submitted by BDM for project planning',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Developer Modules',
                      value: '$assignedModulesCount',
                      icon: Icons.code_rounded,
                      accentColor: const Color(0xFF7C3AED),
                      subtitle: '$awaitingCompletionCount awaiting completion • $pendingReviewCount pending review',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Modules Requiring Corrections',
                      value: '$correctionsCount',
                      icon: Icons.rate_review_rounded,
                      accentColor: AppTheme.danger,
                      subtitle: 'Across all active project modules',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          // Two-column detail panels
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 960;
              final srsCard = _DashboardPanel(
                title: 'Requirements Received from BDM',
                child: reqs.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: EmptyState(
                          icon: Icons.description_outlined,
                          title: 'No requirements yet',
                          message: 'BDM-submitted requirements will appear here.',
                        ),
                      )
                    : Column(
                        children: [
                          for (final r in reqs.take(6))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor:
                                    AppTheme.success.withValues(alpha: 0.12),
                                child: const Icon(
                                  Icons.description_outlined,
                                  size: 17,
                                  color: AppTheme.success,
                                ),
                              ),
                              title: Text(
                                r.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                'Client: ${r.clientName} • BDM: ${r.createdByName}',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const StatusBadge(
                                label: 'Received',
                                color: AppTheme.success,
                              ),
                            ),
                        ],
                      ),
              );

              final activityCard = _DashboardPanel(
                title: 'Recent Project & Module Activities',
                child: topActivities.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: EmptyState(
                          icon: Icons.history_rounded,
                          title: 'No recent activity',
                          message:
                              'Project creations, module assignments, and reviews will appear here.',
                        ),
                      )
                    : Column(
                        children: [
                          for (final a in topActivities)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor:
                                    a.color.withValues(alpha: 0.12),
                                child: Icon(a.icon, size: 17, color: a.color),
                              ),
                              title: Text(
                                a.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${a.subtitle} • ${AppFormatters.dateTime(a.timestamp)}',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                      ),
              );

              if (!isWide) {
                return Column(
                  children: [
                    srsCard,
                    const SizedBox(height: 16),
                    activityCard,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: srsCard),
                  const SizedBox(width: 16),
                  Expanded(child: activityCard),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _ActivityItem {
  const _ActivityItem({
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.color,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final DateTime timestamp;
  final Color color;
  final IconData icon;
}
