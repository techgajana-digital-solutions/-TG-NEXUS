import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/models/meeting_model.dart';
import 'package:tg_nexus/models/todo_model.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class DeveloperDashboardScreen extends ConsumerWidget {
  const DeveloperDashboardScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(projectsStreamProvider);
    final modulesAsync = ref.watch(projectModulesStreamProvider);
    final meetingsAsync = ref.watch(meetingsStreamProvider);
    final todosAsync = ref.watch(todosStreamProvider);

    if (projectsAsync.isLoading || modulesAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final projects = projectsAsync.value ?? const <ProjectRecord>[];
    final myModules = (modulesAsync.value ?? const <ProjectModuleRecord>[])
        .where((m) => m.assignedDeveloperId == currentUser.uid)
        .toList();
    final meetings = (meetingsAsync.value ?? const <MeetingRecord>[])
        .where((m) => m.status == MeetingStatus.scheduled)
        .toList();
    final todos = todosAsync.value ?? const <TodoRecord>[];

    final activeModules = myModules
        .where(
          (m) =>
              m.status == ProjectModuleStatus.assigned ||
              m.status == ProjectModuleStatus.inProgress,
        )
        .length;
    final correctionsCount = myModules
        .where((m) => m.status == ProjectModuleStatus.correctionNeeded)
        .length;
    final pendingReviewCount = myModules
        .where((m) => m.status == ProjectModuleStatus.submitted)
        .length;
    final approvedCount = myModules
        .where((m) => m.status == ProjectModuleStatus.approved)
        .length;
    final ratedModules =
        myModules.where((m) => m.developerRating != null).toList();
    final avgRating = ratedModules.isEmpty
        ? null
        : ratedModules.fold<int>(0, (s, m) => s + m.developerRating!) /
            ratedModules.length;
    final pendingTodos = todos.where((t) => !t.isCompleted).length;
    final overdueTodos = todos.where((t) => t.isOverdue).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Welcome Banner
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
                        : 'D',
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
                        '${currentUser.email} • Assigned Projects & Module Workspace',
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
                      title: 'Assigned Projects',
                      value: '${projects.length}',
                      icon: Icons.folder_copy_rounded,
                      accentColor: AppTheme.primary,
                      subtitle: '${myModules.length} total assigned modules',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Active Modules',
                      value: '$activeModules',
                      icon: Icons.code_rounded,
                      accentColor: const Color(0xFF7C3AED),
                      subtitle: '$pendingReviewCount pending PM review',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Corrections Needed',
                      value: '$correctionsCount',
                      icon: Icons.rate_review_rounded,
                      accentColor: AppTheme.danger,
                      subtitle: 'Modules requiring fixes & resubmission',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Approved Modules',
                      value: '$approvedCount',
                      icon: Icons.verified_rounded,
                      accentColor: AppTheme.success,
                      subtitle: avgRating != null
                          ? 'Avg Rating: ★ ${avgRating.toStringAsFixed(1)}/5 (${ratedModules.length} rated)'
                          : '$pendingTodos pending tasks ($overdueTodos overdue)',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          // Two-column Panels
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 960;
              final modulesPanel = _DevPanel(
                title: 'My Assigned Modules',
                child: myModules.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: EmptyState(
                          icon: Icons.code_off_rounded,
                          title: 'No modules assigned yet',
                          message:
                              'Modules assigned to you by the Project Manager will appear here.',
                        ),
                      )
                    : Column(
                        children: [
                          for (final m in myModules.take(6))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor:
                                    m.status.color.withValues(alpha: 0.12),
                                child: Icon(
                                  Icons.code_rounded,
                                  size: 17,
                                  color: m.status.color,
                                ),
                              ),
                              title: Text(
                                m.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${m.projectName} • ${m.progressPercent}%'
                                '${m.deadline != null ? ' • Due ${AppFormatters.date(m.deadline!)}' : ''}',
                                style: const TextStyle(fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: StatusBadge(
                                label: m.status.label,
                                color: m.status.color,
                              ),
                            ),
                        ],
                      ),
              );

              final schedulePanel = _DevPanel(
                title: 'Upcoming Meetings & Tasks',
                child: (meetings.isEmpty && todos.isEmpty)
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: EmptyState(
                          icon: Icons.event_available_rounded,
                          title: 'Schedule is clear',
                          message:
                              'Scheduled meetings and personal tasks will appear here.',
                        ),
                      )
                    : Column(
                        children: [
                          for (final mt in meetings.take(4))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor: const Color(0xFF2563EB)
                                    .withValues(alpha: 0.12),
                                child: const Icon(
                                  Icons.video_call_rounded,
                                  size: 17,
                                  color: Color(0xFF2563EB),
                                ),
                              ),
                              title: Text(
                                mt.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                AppFormatters.dateTime(mt.dateTime),
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: StatusBadge(
                                label: mt.status.label,
                                color: mt.status.color,
                              ),
                            ),
                          for (final td in todos
                              .where((t) => !t.isCompleted)
                              .take(4))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 17,
                                backgroundColor: td.priority.color
                                    .withValues(alpha: 0.12),
                                child: Icon(
                                  Icons.checklist_rounded,
                                  size: 17,
                                  color: td.priority.color,
                                ),
                              ),
                              title: Text(
                                td.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13.5,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                'Due ${AppFormatters.date(td.dueDate)}'
                                '${(td.projectName ?? '').isNotEmpty ? ' • ${td.projectName}' : ''}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: StatusBadge(
                                label: td.isOverdue
                                    ? 'Overdue'
                                    : td.priority.label,
                                color: td.isOverdue
                                    ? AppTheme.danger
                                    : td.priority.color,
                              ),
                            ),
                        ],
                      ),
              );

              if (!isWide) {
                return Column(
                  children: [
                    modulesPanel,
                    const SizedBox(height: 16),
                    schedulePanel,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: modulesPanel),
                  const SizedBox(width: 16),
                  Expanded(child: schedulePanel),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DevPanel extends StatelessWidget {
  const _DevPanel({required this.title, required this.child});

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
