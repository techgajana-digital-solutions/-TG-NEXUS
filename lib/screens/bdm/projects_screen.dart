import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/providers/notification_providers.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/notifications_panel.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({
    super.key,
    required this.currentUser,
    this.onExploreDeveloper,
    this.isMedia = false,
  });

  final AppUser currentUser;
  final ValueChanged<String>? onExploreDeveloper;
  final bool isMedia;

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
  ProjectStatus? _statusFilter;
  int _currentPage = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _viewProjectDetails(ProjectRecord project) async {
    markSectionSeenSafely(
      context,
      widget.currentUser.uid,
      widget.isMedia
          ? 'bdm_media_project_${project.id}'
          : 'bdm_project_${project.id}',
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _BdmProjectDetailsPage(
          projectId: project.id,
          isAdmin: widget.currentUser.isAdmin,
          isMedia: widget.isMedia,
          onExploreDeveloper: widget.onExploreDeveloper,
        ),
      ),
    );
  }

  DataRow _buildReadOnlyRow(
    ProjectRecord p,
    List<ProjectModuleRecord> allModules,
    Map<String, DateTime> readTimes,
    bool readTimesLoaded,
  ) {
    final pMods = allModules.where((m) => m.projectId == p.id).toList();
    final completedCount =
        pMods.where((m) => m.status == ProjectModuleStatus.approved).length;
    final pendingCount = pMods.length - completedCount;
    final seenAt = readTimes[
        widget.isMedia ? 'bdm_media_project_${p.id}' : 'bdm_project_${p.id}'];
    final unreadUpdates = !readTimesLoaded
        ? 0
        : pMods.where((m) {
            final eventAt = m.updatedAt ?? m.approvedAt ?? m.createdAt;
            if (eventAt == null) return false;
            return seenAt == null || eventAt.isAfter(seenAt);
          }).length;

    return DataRow(
      cells: [
        DataCell(
          InkWell(
            onTap: () => _viewProjectDetails(p),
            child: Row(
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
          ),
        ),
        DataCell(Text(p.clientName)),
        DataCell(
          Text(
            (p.requirementTitle ?? '').isEmpty ? '—' : p.requirementTitle!,
          ),
        ),
        DataCell(
          Text(
            pMods.isEmpty
                ? 'No modules yet'
                : '$completedCount/${pMods.length} completed'
                    '${pendingCount > 0 ? ' ($pendingCount pending)' : ''}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: pendingCount > 0 ? AppTheme.warning : AppTheme.success,
            ),
          ),
        ),
        DataCell(
          Text(
            AppFormatters.currency(p.budget),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        DataCell(
          StatusBadge(
            label: p.effectiveStatus(pMods).label,
            color: p.effectiveStatus(pMods).color,
          ),
        ),
        DataCell(
          IconButton(
            tooltip: 'View Project & Modules',
            onPressed: () => _viewProjectDetails(p),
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
    final projectsAsync = ref.watch(
      widget.isMedia ? mediaProjectsStreamProvider : projectsStreamProvider,
    );
    final modules = (widget.isMedia
            ? ref.watch(mediaModulesStreamProvider).value
            : ref.watch(projectModulesStreamProvider).value) ??
        const <ProjectModuleRecord>[];
    final readTimesAsync = ref.watch(sectionReadTimesProvider);
    final readTimesLoaded =
        !readTimesAsync.isLoading || readTimesAsync.hasValue;
    final readTimes = readTimesAsync.value ?? const <String, DateTime>{};

    return Padding(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                                setState(() => _search = '');
                              },
                              icon: const Icon(Icons.clear_rounded, size: 18),
                            )
                          : null,
                    ),
                  ),
                ),
                SizedBox(
                  width: 175,
                  child: DropdownButtonFormField<ProjectStatus?>(
                    isExpanded: true,
                    initialValue: _statusFilter,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: [
                      const DropdownMenuItem<ProjectStatus?>(
                        value: null,
                        child: Text(
                          'All Statuses',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final s in ProjectStatus.values)
                        DropdownMenuItem(
                          value: s,
                          child: Text(s.label, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _statusFilter = v;
                      _currentPage = 0;
                    }),
                  ),
                ),
                Chip(
                  avatar: const Icon(Icons.visibility_outlined, size: 16),
                  label: Text(
                    widget.isMedia
                        ? 'Read-only (Managed by Media Manager)'
                        : 'Read-only (Managed by Project Manager)',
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
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load projects',
                  message: '$err',
                ),
                data: (projects) {
                  final filtered = projects.where((p) {
                    final q = _search.trim().toLowerCase();
                    final matchesSearch = q.isEmpty ||
                        p.name.toLowerCase().contains(q) ||
                        p.clientName.toLowerCase().contains(q);
                    final pMods =
                        modules.where((m) => m.projectId == p.id).toList();
                    final matchesStatus = _statusFilter == null ||
                        p.effectiveStatus(pMods) == _statusFilter;
                    return matchesSearch && matchesStatus;
                  }).toList();

                  if (filtered.isEmpty) {
                    return const EmptyState(
                      icon: Icons.folder_copy_rounded,
                      title: 'No projects found',
                      message:
                          'Projects created by the Project Manager will appear here.',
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
                          minWidth: 960,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              AppTheme.surfaceSubtle,
                            ),
                            columns: const [
                              DataColumn(label: Text('PROJECT NAME')),
                              DataColumn(label: Text('CLIENT')),
                              DataColumn(label: Text('REQUIREMENT')),
                              DataColumn(label: Text('MODULES')),
                              DataColumn(label: Text('BUDGET')),
                              DataColumn(label: Text('STATUS')),
                              DataColumn(label: Text('ACTIONS')),
                            ],
                            rows: [
                              for (final p in pageItems)
                                _buildReadOnlyRow(
                                  p,
                                  modules,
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
                        onPageChanged: (p) => setState(() => _currentPage = p),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BdmProjectDetailsPage extends ConsumerWidget {
  const _BdmProjectDetailsPage({
    required this.projectId,
    required this.isAdmin,
    this.isMedia = false,
    this.onExploreDeveloper,
  });

  final String projectId;
  final bool isAdmin;
  final bool isMedia;
  final ValueChanged<String>? onExploreDeveloper;

  Future<void> _showDeveloperQuickView(
    BuildContext context,
    ProjectModuleRecord module,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.person_outline_rounded, color: AppTheme.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(module.assignedDeveloperName)),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Module: ${module.title}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text('Status: ${module.displayStatusLabel} (${module.progressPercent}%)'),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      color: Color(0xFFF59E0B),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      module.developerRating != null
                          ? 'Module Rating: ${module.developerRating} / 5'
                          : 'Module Rating: Not rated yet',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
              ),
              if (module.effectiveApprovalNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'PM Note: ${module.effectiveApprovalNotes}',
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ],
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          if (onExploreDeveloper != null)
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                Navigator.of(context).pop();
                onExploreDeveloper!(module.assignedDeveloperId);
              },
              icon: const Icon(Icons.explore_outlined, size: 17),
              label: const Text('Explore the Developer'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = (isMedia
            ? ref.watch(mediaProjectsStreamProvider).value
            : ref.watch(projectsStreamProvider).value) ??
        const <ProjectRecord>[];
    final project = projects.cast<ProjectRecord?>().firstWhere(
          (p) => p?.id == projectId,
          orElse: () => null,
        );
    final modules = ((isMedia
                ? ref.watch(mediaModulesStreamProvider).value
                : ref.watch(projectModulesStreamProvider).value) ??
            const <ProjectModuleRecord>[])
        .where((m) => m.projectId == projectId)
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

    final completed =
        modules.where((m) => m.status == ProjectModuleStatus.approved).length;
    final pending = modules.length - completed;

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
                    tooltip: 'Back to Project List',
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
                          '${project.createdByName.isNotEmpty ? ' • Managed by ${project.createdByName}' : ''}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Chip(
                    avatar: Icon(Icons.visibility_outlined, size: 16),
                    label: Text('Read-only'),
                  ),
                  const SizedBox(width: 10),
                  StatusBadge(
                    label: project.effectiveStatus(modules).label,
                    color: project.effectiveStatus(modules).color,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppTheme.pagePadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Project summary card
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Wrap(
                        spacing: 28,
                        runSpacing: 12,
                        children: [
                          _BdmInfoChip('Client', project.clientName),
                          if ((project.requirementTitle ?? '').isNotEmpty)
                            _BdmInfoChip(
                              'Linked Requirement',
                              project.requirementTitle!,
                            ),
                          _BdmInfoChip(
                            'Target Deadline',
                            project.targetEndDate != null
                                ? AppFormatters.date(project.targetEndDate!)
                                : 'Not set',
                          ),
                          _BdmInfoChip(
                            'Modules Progress',
                            '$completed Completed • $pending Pending',
                          ),
                          if (project.description.isNotEmpty)
                            SizedBox(
                              width: double.infinity,
                              child: Text(
                                project.description,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Modules list
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Text(
                                'Project Modules (${modules.length})',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '$completed Completed • $pending Pending',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const Divider(),
                          if (modules.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 28),
                              child: EmptyState(
                                icon: Icons.view_module_outlined,
                                title: 'No modules added yet',
                                message:
                                    'Modules created by the Project Manager will appear here.',
                              ),
                            )
                          else
                            for (final m in modules) ...[
                              Container(
                                margin: const EdgeInsets.only(top: 12),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            m.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14.5,
                                            ),
                                          ),
                                        ),
                                        StatusBadge(
                                          label: (!isAdmin &&
                                                  m.status ==
                                                      ProjectModuleStatus
                                                          .approved)
                                              ? 'Completed'
                                              : m.displayStatusLabel,
                                          color: m.displayStatusColor,
                                        ),
                                        if (isAdmin &&
                                            m.assignedDeveloperId
                                                .isNotEmpty) ...[
                                          const SizedBox(width: 8),
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                _showDeveloperQuickView(
                                              context,
                                              m,
                                            ),
                                            icon: const Icon(
                                              Icons.person_search_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('View Developer'),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${isAdmin ? 'Developer: ${m.assignedDeveloperName} • ' : ''}'
                                      'Progress: ${m.progressPercent}%'
                                      '${m.deadline != null ? ' • Deadline: ${AppFormatters.date(m.deadline!)}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    if (m.description.trim().isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      for (var idx = 0;
                                          idx <
                                              m.description
                                                  .split('\n')
                                                  .where(
                                                    (l) => l.trim().isNotEmpty,
                                                  )
                                                  .length;
                                          idx++)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 3),
                                          child: Text(
                                            '${idx + 1}. ${m.description.split('\n').where((l) => l.trim().isNotEmpty).elementAt(idx).trim()}',
                                            style:
                                                const TextStyle(fontSize: 13),
                                          ),
                                        ),
                                    ],
                                    const SizedBox(height: 10),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: (m.progressPercent / 100)
                                            .clamp(0.0, 1.0),
                                        minHeight: 6,
                                        backgroundColor: AppTheme.border,
                                        color: m.status.color,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BdmInfoChip extends StatelessWidget {
  const _BdmInfoChip(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.textMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
          ),
        ),
      ],
    );
  }
}
