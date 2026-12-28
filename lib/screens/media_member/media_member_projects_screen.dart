import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/providers/notification_providers.dart';
import 'package:tg_nexus/services/media_service.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/notifications_panel.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class MediaMemberProjectsScreen extends ConsumerStatefulWidget {
  const MediaMemberProjectsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<MediaMemberProjectsScreen> createState() =>
      _MediaMemberProjectsScreenState();
}

class _MediaMemberProjectsScreenState
    extends ConsumerState<MediaMemberProjectsScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  ProjectStatus? _statusFilter;
  int _currentPage = 0;
  static const int _rowsPerPage = 10;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openProjectDetails(ProjectRecord project) async {
    markSectionSeenSafely(
      context,
      widget.currentUser.uid,
      'mm_member_project_${project.id}',
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _MediaMemberProjectDetailPage(
          projectId: project.id,
          currentUser: widget.currentUser,
        ),
      ),
    );
  }

  DataRow _buildProjectRow(
    ProjectRecord p,
    List<ProjectModuleRecord> myProjectModules,
    Map<String, DateTime> readTimes,
    bool readTimesLoaded,
  ) {
    final approved = myProjectModules
        .where((m) => m.status == ProjectModuleStatus.approved)
        .length;
    final corrections = myProjectModules
        .where((m) => m.status == ProjectModuleStatus.correctionNeeded)
        .length;
    final pendingRev = myProjectModules
        .where((m) => m.status == ProjectModuleStatus.submitted)
        .length;

    final seenAt = readTimes['mm_member_project_${p.id}'];
    final unreadUpdates = !readTimesLoaded
        ? 0
        : myProjectModules.where((m) {
            DateTime? eventAt;
            if (m.status == ProjectModuleStatus.assigned) {
              eventAt = m.updatedAt ?? m.createdAt;
            } else if (m.status == ProjectModuleStatus.correctionNeeded) {
              eventAt = m.correctionRequestedAt ?? m.updatedAt ?? m.createdAt;
            } else if (m.status == ProjectModuleStatus.approved) {
              eventAt = m.approvedAt ?? m.updatedAt ?? m.createdAt;
            } else {
              return false;
            }
            if (eventAt == null) return false;
            return seenAt == null || eventAt.isAfter(seenAt);
          }).length;

    final moduleSummary = StringBuffer(
      '$approved/${myProjectModules.length} approved',
    );
    if (corrections > 0) {
      moduleSummary.write(' ($corrections correction)');
    } else if (pendingRev > 0) {
      moduleSummary.write(' ($pendingRev review)');
    }

    return DataRow(
      cells: [
        DataCell(
          InkWell(
            onTap: () => _openProjectDetails(p),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    if (unreadUpdates > 0)
                      SidebarUnreadBadge(count: unreadUpdates),
                  ],
                ),
                if ((p.requirementTitle ?? '').isNotEmpty)
                  Text(
                    'Req: ${p.requirementTitle}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
        DataCell(Text(p.clientName)),
        DataCell(
          Text(
            moduleSummary.toString(),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: corrections > 0
                  ? AppTheme.danger
                  : (pendingRev > 0 ? AppTheme.warning : AppTheme.textPrimary),
            ),
          ),
        ),
        DataCell(
          Text(
            p.targetEndDate != null
                ? AppFormatters.date(p.targetEndDate!)
                : '—',
          ),
        ),
        DataCell(
          StatusBadge(
            label: p.status.label,
            color: p.status.color,
          ),
        ),
        DataCell(
          IconButton(
            tooltip: 'Open Assigned Modules',
            onPressed: () => _openProjectDetails(p),
            icon: const Icon(
              Icons.visibility_outlined,
              size: 19,
              color: AppTheme.primary,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final modulesAsync = ref.watch(mediaModulesStreamProvider);
    final projectsAsync = ref.watch(mediaProjectsStreamProvider);
    final readTimesAsync = ref.watch(sectionReadTimesProvider);
    final readTimesLoaded =
        !readTimesAsync.isLoading || readTimesAsync.hasValue;
    final readTimes = readTimesAsync.value ?? const <String, DateTime>{};

    return Padding(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: modulesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Unable to load assigned modules',
          message: '$err',
        ),
        data: (allModules) {
          final myModules = allModules
              .where((m) => m.assignedDeveloperId == widget.currentUser.uid)
              .toList();

          final myProjectIds = myModules.map((m) => m.projectId).toSet();

          final assignedOrActive = myModules
              .where(
                (m) =>
                    m.status == ProjectModuleStatus.assigned ||
                    m.status == ProjectModuleStatus.inProgress,
              )
              .length;
          final corrections = myModules
              .where((m) => m.status == ProjectModuleStatus.correctionNeeded)
              .length;
          final pendingReview = myModules
              .where((m) => m.status == ProjectModuleStatus.submitted)
              .length;
          final approved = myModules
              .where((m) => m.status == ProjectModuleStatus.approved)
              .length;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 1000
                      ? 4
                      : constraints.maxWidth >= 600
                          ? 2
                          : 1;
                  const spacing = 12.0;
                  final w =
                      (constraints.maxWidth - (cols - 1) * spacing) / cols;
                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Active Modules',
                          value: '$assignedOrActive',
                          icon: Icons.perm_media_rounded,
                          accentColor: AppTheme.primary,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Corrections Needed',
                          value: '$corrections',
                          icon: Icons.rate_review_rounded,
                          accentColor: AppTheme.danger,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Pending Manager Review',
                          value: '$pendingReview',
                          icon: Icons.hourglass_top_rounded,
                          accentColor: AppTheme.warning,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Approved',
                          value: '$approved',
                          icon: Icons.verified_rounded,
                          accentColor: AppTheme.success,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: AppTheme.border),
                  boxShadow: AppTheme.cardShadow,
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() {
                          _search = v;
                          _currentPage = 0;
                        }),
                        decoration: InputDecoration(
                          hintText: 'Search project, client...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 19),
                          suffixIcon: _search.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() {
                                      _search = '';
                                      _currentPage = 0;
                                    });
                                  },
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                )
                              : null,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 180,
                      child: DropdownButtonFormField<ProjectStatus?>(
                        isExpanded: true,
                        initialValue: _statusFilter,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: [
                          const DropdownMenuItem<ProjectStatus?>(
                            value: null,
                            child: Text('All Statuses',
                                overflow: TextOverflow.ellipsis),
                          ),
                          for (final s in ProjectStatus.values)
                            DropdownMenuItem(
                              value: s,
                              child: Text(s.label,
                                  overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _statusFilter = v;
                          _currentPage = 0;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                    border: Border.all(color: AppTheme.border),
                    boxShadow: AppTheme.cardShadow,
                  ),
                  child: projectsAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (err, _) => EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Unable to load projects',
                      message: '$err',
                    ),
                    data: (allProjects) {
                      final myProjects = allProjects
                          .where((p) => myProjectIds.contains(p.id))
                          .toList();

                      final filtered = myProjects.where((p) {
                        final q = _search.trim().toLowerCase();
                        final matchesSearch = q.isEmpty ||
                            p.name.toLowerCase().contains(q) ||
                            p.clientName.toLowerCase().contains(q) ||
                            (p.requirementTitle ?? '')
                                .toLowerCase()
                                .contains(q);
                        final matchesStatus =
                            _statusFilter == null || p.status == _statusFilter;
                        return matchesSearch && matchesStatus;
                      }).toList();

                      if (filtered.isEmpty) {
                        return const EmptyState(
                          icon: Icons.folder_off_outlined,
                          title: 'No assigned media projects found',
                          message:
                              'Projects with modules assigned to you by your Media Manager will appear here.',
                        );
                      }

                      final totalPages =
                          (filtered.length / _rowsPerPage).ceil().clamp(1, 9999);
                      final safePage = _currentPage.clamp(0, totalPages - 1);
                      final pageItems = filtered
                          .skip(safePage * _rowsPerPage)
                          .take(_rowsPerPage)
                          .toList();

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: FullWidthTableContainer(
                              minWidth: 920,
                              child: DataTable(
                                headingRowColor: WidgetStateProperty.all(
                                  AppTheme.surfaceSubtle,
                                ),
                                columns: const [
                                  DataColumn(label: Text('PROJECT')),
                                  DataColumn(label: Text('CLIENT')),
                                  DataColumn(label: Text('MY MODULES')),
                                  DataColumn(label: Text('TARGET DATE')),
                                  DataColumn(label: Text('STATUS')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final p in pageItems)
                                    _buildProjectRow(
                                      p,
                                      myModules
                                          .where((m) => m.projectId == p.id)
                                          .toList(),
                                      readTimes,
                                      readTimesLoaded,
                                    ),
                                ],
                              ),
                            ),
                          ),
                          TablePaginationBar(
                            totalItems: filtered.length,
                            currentPage: safePage,
                            rowsPerPage: _rowsPerPage,
                            onPageChanged: (p) =>
                                setState(() => _currentPage = p),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MediaMemberProjectDetailPage extends ConsumerStatefulWidget {
  const _MediaMemberProjectDetailPage({
    required this.projectId,
    required this.currentUser,
  });

  final String projectId;
  final AppUser currentUser;

  @override
  ConsumerState<_MediaMemberProjectDetailPage> createState() =>
      _MediaMemberProjectDetailPageState();
}

class _MediaMemberProjectDetailPageState
    extends ConsumerState<_MediaMemberProjectDetailPage> {
  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppTheme.danger : AppTheme.success,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openModuleWorkspace(
    ProjectModuleRecord module,
    ProjectRecord project,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MediaMemberModuleDialog(
        module: module,
        project: project,
        member: widget.currentUser,
        onUpdated: (msg) => _toast(msg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final projects =
        ref.watch(mediaProjectsStreamProvider).value ?? const <ProjectRecord>[];
    final project = projects.cast<ProjectRecord?>().firstWhere(
          (p) => p?.id == widget.projectId,
          orElse: () => null,
        );
    final myModules = (ref.watch(mediaModulesStreamProvider).value ??
            const <ProjectModuleRecord>[])
        .where(
          (m) =>
              m.projectId == widget.projectId &&
              m.assignedDeveloperId == widget.currentUser.uid,
        )
        .toList();

    if (project == null) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(title: const Text('Project Details')),
        body: const EmptyState(
          icon: Icons.folder_off_outlined,
          title: 'Project not found',
          message: 'This project may have been deleted.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(bottom: BorderSide(color: AppTheme.border)),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          project.name,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Client: ${project.clientName}'
                          '${project.createdByName.isNotEmpty ? ' • Media Manager: ${project.createdByName}' : ''}'
                          '${project.targetEndDate != null ? ' • Target: ${AppFormatters.date(project.targetEndDate!)}' : ''}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    label: project.status.label,
                    color: project.status.color,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (project.description.isNotEmpty ||
                        (project.requirementTitle ?? '').isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius:
                              BorderRadius.circular(AppTheme.cardRadius),
                          border: Border.all(color: AppTheme.border),
                          boxShadow: AppTheme.cardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if ((project.requirementTitle ?? '').isNotEmpty) ...[
                              Text(
                                'Requirement: ${project.requirementTitle}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primary,
                                ),
                              ),
                              if (project.description.isNotEmpty)
                                const SizedBox(height: 6),
                            ],
                            if (project.description.isNotEmpty)
                              Text(
                                project.description,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary,
                                  height: 1.4,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Text(
                      'My Assigned Modules (${myModules.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (myModules.isEmpty)
                      const EmptyState(
                        icon: Icons.perm_media_outlined,
                        title: 'No modules assigned',
                        message:
                            'No modules in this project are currently assigned to you.',
                      )
                    else
                      for (var i = 0; i < myModules.length; i++) ...[
                        _buildModuleCard(myModules[i], project),
                        if (i < myModules.length - 1)
                          const SizedBox(height: 12),
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModuleCard(ProjectModuleRecord m, ProjectRecord project) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(
          color: m.status == ProjectModuleStatus.correctionNeeded
              ? AppTheme.danger.withValues(alpha: 0.45)
              : AppTheme.border,
        ),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.title,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    if (m.description.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        m.description,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              StatusBadge(
                label: m.status.label,
                color: m.status.color,
              ),
              if (m.developerRating != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star_rounded,
                        size: 15,
                        color: Color(0xFFF59E0B),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${m.developerRating}/5',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (m.requirementPoints.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (var idx = 0; idx < m.requirementPoints.length; idx++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text(
                        '${idx + 1}.',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        m.requirementPoints[idx],
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          if (m.status == ProjectModuleStatus.correctionNeeded &&
              m.correctionNotes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.danger.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                'Manager Correction Request: ${m.correctionNotes}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.danger,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Progress: ${m.progressPercent}%'
                      '${m.deadline != null ? ' • Deadline: ${AppFormatters.date(m.deadline!)}' : ''}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: (m.progressPercent / 100).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: AppTheme.surfaceSubtle,
                        color: m.status.color,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              ElevatedButton.icon(
                onPressed: () => _openModuleWorkspace(m, project),
                icon: Icon(
                  m.status == ProjectModuleStatus.correctionNeeded
                      ? Icons.build_outlined
                      : Icons.open_in_new_rounded,
                  size: 16,
                ),
                label: Text(
                  m.status == ProjectModuleStatus.approved
                      ? 'View Details'
                      : (m.status == ProjectModuleStatus.correctionNeeded
                          ? 'Fix & Resubmit'
                          : 'Open Workspace'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MediaMemberModuleDialog extends ConsumerStatefulWidget {
  const _MediaMemberModuleDialog({
    required this.module,
    required this.project,
    required this.member,
    required this.onUpdated,
  });

  final ProjectModuleRecord module;
  final ProjectRecord? project;
  final AppUser member;
  final ValueChanged<String> onUpdated;

  @override
  ConsumerState<_MediaMemberModuleDialog> createState() =>
      _MediaMemberModuleDialogState();
}

class _MediaMemberModuleDialogState
    extends ConsumerState<_MediaMemberModuleDialog> {
  late final TextEditingController _notesCtrl;
  late double _progress;
  bool _saving = false;
  String? _error;

  bool get _canEdit =>
      widget.module.status != ProjectModuleStatus.approved &&
      widget.module.status != ProjectModuleStatus.submitted;

  @override
  void initState() {
    super.initState();
    _notesCtrl = TextEditingController(text: widget.module.submissionNotes);
    _progress = widget.module.progressPercent.toDouble().clamp(0, 100);
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save({required bool submitForReview}) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(mediaServiceProvider).updateMemberModule(
            module: widget.module,
            nextStatus: submitForReview
                ? ProjectModuleStatus.submitted
                : ProjectModuleStatus.inProgress,
            progressPercent: _progress.round(),
            submissionNotes: _notesCtrl.text,
            member: widget.member,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onUpdated(
          submitForReview
              ? 'Module submitted to Media Manager for review.'
              : 'Module progress saved.',
        );
      }
    } on MediaServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to update module: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.module;
    final p = widget.project;
    return AlertDialog(
      title: Text('${m.title} — ${m.projectName}'),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
                const SizedBox(height: 10),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  StatusBadge(label: m.status.label, color: m.status.color),
                  Text('Client: ${m.clientName}'),
                  if (m.deadline != null)
                    Text('Deadline: ${AppFormatters.date(m.deadline!)}'),
                  if (p != null && (p.requirementTitle ?? '').isNotEmpty)
                    Text('Requirement: ${p.requirementTitle}'),
                ],
              ),
              const Divider(height: 20),
              const Text(
                'Module Points & Requirements',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              if (m.requirementPoints.isEmpty)
                const Text('—')
              else
                for (var idx = 0; idx < m.requirementPoints.length; idx++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${idx + 1}.',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            m.requirementPoints[idx],
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
              if (m.instructions.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Text(
                  'Media Manager Instructions',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(m.instructions),
              ],
              if (m.correctionNotes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.danger.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Media Manager Correction Instructions',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.danger,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        m.correctionNotes,
                        style: const TextStyle(color: AppTheme.danger),
                      ),
                    ],
                  ),
                ),
              ],
              const Divider(height: 22),
              if (_canEdit) ...[
                Text(
                  'Progress: ${_progress.round()}%',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Slider(
                  value: _progress,
                  min: 0,
                  max: 100,
                  divisions: 20,
                  label: '${_progress.round()}%',
                  onChanged: (v) => setState(() => _progress = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Work / Submission Notes',
                    hintText:
                        'Summarize completed work, fixes, or deliverable links...',
                  ),
                ),
              ] else ...[
                Text(
                  m.status == ProjectModuleStatus.approved
                      ? 'This module has been approved by ${m.approvedByName}'
                          '${m.developerRating != null ? ' • Rating: ${m.developerRating}/5 ★' : ''}.'
                      : 'This module is currently awaiting Media Manager review.',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: m.status.color,
                  ),
                ),
                if (m.status == ProjectModuleStatus.approved &&
                    m.effectiveApprovalNotes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Manager Approval Note: ${m.effectiveApprovalNotes}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ],
                if (m.submissionNotes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text('Submission Notes: ${m.submissionNotes}'),
                ],
              ],
              if (m.history.isNotEmpty) ...[
                const Divider(height: 22),
                const Text(
                  'Submission & Review History',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 6),
                for (final h in m.history.reversed.take(12))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• ${h.action} — ${h.actorName}'
                      '${h.note.isNotEmpty ? ': ${h.note}' : ''}'
                      ' (${AppFormatters.dateTime(h.timestamp)})',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (_canEdit) ...[
          OutlinedButton(
            onPressed: _saving ? null : () => _save(submitForReview: false),
            child: const Text('Save Progress'),
          ),
          ElevatedButton.icon(
            onPressed: _saving ? null : () => _save(submitForReview: true),
            icon: const Icon(Icons.send_rounded, size: 16),
            label: Text(
              m.status == ProjectModuleStatus.correctionNeeded
                  ? 'Resubmit Corrected Work'
                  : 'Submit for Review',
            ),
          ),
        ],
      ],
    );
  }
}

