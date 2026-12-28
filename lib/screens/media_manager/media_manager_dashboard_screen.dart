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

class MediaManagerDashboardScreen extends ConsumerWidget {
  const MediaManagerDashboardScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(mediaProjectsStreamProvider);
    final reqsAsync = ref.watch(requirementsStreamProvider);
    final modulesAsync = ref.watch(mediaModulesStreamProvider);

    if (projectsAsync.isLoading ||
        reqsAsync.isLoading ||
        modulesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final projects = projectsAsync.value ?? const <ProjectRecord>[];
    final reqs = (reqsAsync.value ?? const <RequirementRecord>[])
        .where((r) => r.targetDepartment == 'media')
        .toList();
    final modules = modulesAsync.value ?? const <ProjectModuleRecord>[];

    final totalProjects = projects.length;
    ProjectStatus effectiveProjectStatus(ProjectRecord p) => p.effectiveStatus(
          modules.where((m) => m.projectId == p.id).toList(),
        );
    final activeProjects = projects
        .where((p) => effectiveProjectStatus(p) == ProjectStatus.inProgress)
        .length;
    final completedProjects = projects
        .where((p) => effectiveProjectStatus(p) == ProjectStatus.completed)
        .length;
    final pendingProjects = projects
        .where(
          (p) =>
              effectiveProjectStatus(p) == ProjectStatus.planning ||
              effectiveProjectStatus(p) == ProjectStatus.onHold,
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
            note: h.note,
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
            note: h.note,
            timestamp: h.timestamp,
            color: r.status.color,
            icon: Icons.description_outlined,
          ),
        );
      }
    }
    recentActivities.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final topActivities = recentActivities.take(10).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                        : 'M',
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
                        '${currentUser.email} • Live Firestore Media Project & Module Overview',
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
                      subtitle:
                          '$activeProjects active • $completedProjects completed • $pendingProjects pending',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Requirements Received',
                      value: '${reqs.length}',
                      icon: Icons.description_rounded,
                      accentColor: const Color(0xFF2563EB),
                      subtitle: 'Submitted by BDM for media planning',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Media Modules',
                      value: '$assignedModulesCount',
                      icon: Icons.perm_media_rounded,
                      accentColor: const Color(0xFFDB2777),
                      subtitle:
                          '$awaitingCompletionCount awaiting completion • $pendingReviewCount pending review',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Modules Requiring Corrections',
                      value: '$correctionsCount',
                      icon: Icons.rate_review_rounded,
                      accentColor: AppTheme.danger,
                      subtitle: 'Across all active media modules',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 960;
              final reqsCard = _DashboardPanel(
                title: 'Requirements Received from BDM',
                child: reqs.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: EmptyState(
                          icon: Icons.description_outlined,
                          title: 'No requirements yet',
                          message:
                              'BDM-submitted media requirements will appear here.',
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
                trailing: recentActivities.isEmpty
                    ? null
                    : TextButton.icon(
                        onPressed: () => _openAllActivitiesDialog(
                          context,
                          recentActivities,
                        ),
                        icon: const Icon(Icons.explore_outlined, size: 17),
                        label: const Text('Explore'),
                      ),
                child: topActivities.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: EmptyState(
                          icon: Icons.history_rounded,
                          title: 'No recent activity',
                          message:
                              'Media project creations, module assignments, and reviews will appear here.',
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
                    reqsCard,
                    const SizedBox(height: 16),
                    activityCard,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: reqsCard),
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

  Future<void> _openAllActivitiesDialog(
    BuildContext context,
    List<_ActivityItem> activities,
  ) async {
    var query = '';
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final filtered = activities.where((a) {
            final q = query.trim().toLowerCase();
            return q.isEmpty ||
                a.title.toLowerCase().contains(q) ||
                a.subtitle.toLowerCase().contains(q) ||
                a.note.toLowerCase().contains(q);
          }).toList();
          return Dialog(
            backgroundColor: AppTheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            child: SizedBox(
              width: 760,
              height: MediaQuery.of(ctx).size.height * 0.85,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.history_rounded,
                          color: AppTheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'All Project & Module Activities (${filtered.length})',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
                    child: TextField(
                      onChanged: (v) => setLocal(() => query = v),
                      decoration: const InputDecoration(
                        hintText: 'Search project, module, member, manager...',
                        prefixIcon: Icon(Icons.search_rounded, size: 19),
                      ),
                    ),
                  ),
                  Expanded(
                    child: filtered.isEmpty
                        ? const EmptyState(
                            icon: Icons.history_rounded,
                            title: 'No matching activities',
                            message: 'Try a different search term.',
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(18),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (_, i) {
                              final a = filtered[i];
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 18,
                                      backgroundColor:
                                          a.color.withValues(alpha: 0.14),
                                      child: Icon(
                                        a.icon,
                                        size: 18,
                                        color: a.color,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            a.title,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${a.subtitle} • ${AppFormatters.dateTime(a.timestamp)}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                          if (a.note.trim().isNotEmpty) ...[
                                            const SizedBox(height: 5),
                                            Text(
                                              a.note.trim(),
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                color: AppTheme.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _DashboardPanel extends StatelessWidget {
  const _DashboardPanel({
    required this.title,
    this.trailing,
    required this.child,
  });

  final String title;
  final Widget? trailing;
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
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              ?trailing,
            ],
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
    this.note = '',
    required this.timestamp,
    required this.color,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final String note;
  final DateTime timestamp;
  final Color color;
  final IconData icon;
}
