import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/providers/notification_providers.dart';
import 'package:tg_nexus/services/bdm_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/notifications_panel.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class PmProjectsScreen extends ConsumerStatefulWidget {
  const PmProjectsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<PmProjectsScreen> createState() => _PmProjectsScreenState();
}

class _PmProjectsScreenState extends ConsumerState<PmProjectsScreen> {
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

  Future<void> _openProjectForm({
    ProjectRecord? existing,
    List<RequirementRecord> requirements = const [],
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PmProjectFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        requirements: requirements,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Project updated in Firestore.' : 'Project created.',
        ),
      ),
    );
  }

  Future<void> _openProjectDetails(ProjectRecord project) async {
    markSectionSeenSafely(
      context,
      widget.currentUser.uid,
      'pm_project_${project.id}',
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _PmProjectDetailPage(
          projectId: project.id,
          currentUser: widget.currentUser,
        ),
      ),
    );
  }

  Future<void> _deleteProject(ProjectRecord project) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Project',
      message: 'Permanently delete project "${project.name}" from Firestore?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(bdmServiceProvider).deleteProject(project.id);
      _toast('Project "${project.name}" deleted.');
    } catch (e) {
      _toast('Failed to delete project: $e', isError: true);
    }
  }

  DataRow _buildProjectRow(
    ProjectRecord p,
    List<ProjectModuleRecord> modules,
    List<RequirementRecord> reqs,
    Map<String, DateTime> readTimes,
    bool readTimesLoaded,
  ) {
    final pMods = modules.where((m) => m.projectId == p.id).toList();
    final displayStatus = p.effectiveStatus(pMods);
    final approved =
        pMods.where((m) => m.status == ProjectModuleStatus.approved).length;
    final pendingRev =
        pMods.where((m) => m.status == ProjectModuleStatus.submitted).length;
    final seenAt = readTimes['pm_project_${p.id}'];
    final unreadUpdates = !readTimesLoaded
        ? 0
        : pMods.where((m) {
            if (m.status != ProjectModuleStatus.inProgress &&
                m.status != ProjectModuleStatus.submitted) {
              return false;
            }
            final eventAt = m.updatedAt ?? m.submittedAt ?? m.createdAt;
            if (eventAt == null) return false;
            return seenAt == null || eventAt.isAfter(seenAt);
          }).length;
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
        DataCell(Text(p.createdByName.isEmpty ? '—' : p.createdByName)),
        DataCell(
          Text(
            pMods.isEmpty
                ? '0 modules'
                : '$approved/${pMods.length} approved'
                    '${pendingRev > 0 ? ' ($pendingRev review)' : ''}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: pendingRev > 0 ? AppTheme.warning : AppTheme.textPrimary,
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
            label: displayStatus.label,
            color: displayStatus.color,
          ),
        ),
        DataCell(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Open Project & Modules',
                onPressed: () => _openProjectDetails(p),
                icon: const Icon(
                  Icons.visibility_outlined,
                  size: 19,
                  color: AppTheme.primary,
                ),
              ),
              IconButton(
                tooltip: 'Edit Project',
                onPressed: () => _openProjectForm(
                  existing: p,
                  requirements: reqs,
                ),
                icon: const Icon(Icons.edit_outlined, size: 19),
              ),
              IconButton(
                tooltip: 'Delete Project',
                onPressed: () => _deleteProject(p),
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 19,
                  color: AppTheme.danger,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsStreamProvider);
    final reqs =
        ref.watch(requirementsStreamProvider).value ?? const <RequirementRecord>[];
    final modules =
        ref.watch(projectModulesStreamProvider).value ?? const <ProjectModuleRecord>[];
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
                      hintText: 'Search project, client, BDM...',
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
                        child: Text('All Statuses', overflow: TextOverflow.ellipsis),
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
                ElevatedButton.icon(
                  onPressed: () => _openProjectForm(requirements: reqs),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New Project'),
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
                        p.clientName.toLowerCase().contains(q) ||
                        p.createdByName.toLowerCase().contains(q);
                    final pMods =
                        modules.where((m) => m.projectId == p.id).toList();
                    final matchesStatus = _statusFilter == null ||
                        p.effectiveStatus(pMods) == _statusFilter;
                    return matchesSearch && matchesStatus;
                  }).toList();

                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: Icons.folder_copy_outlined,
                      title: 'No projects found',
                      message: 'Create a project or add modules to get started.',
                      action: ElevatedButton.icon(
                        onPressed: () => _openProjectForm(requirements: reqs),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New Project'),
                      ),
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
                          minWidth: 980,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              AppTheme.surfaceSubtle,
                            ),
                            columns: const [
                              DataColumn(label: Text('PROJECT')),
                              DataColumn(label: Text('CLIENT')),
                              DataColumn(label: Text('ORIGINATING BDM')),
                              DataColumn(label: Text('MODULES')),
                              DataColumn(label: Text('TARGET DATE')),
                              DataColumn(label: Text('STATUS')),
                              DataColumn(label: Text('ACTIONS')),
                            ],
                            rows: [
                              for (final p in pageItems)
                                _buildProjectRow(
                                  p,
                                  modules,
                                  reqs,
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

class _PmProjectDetailPage extends ConsumerStatefulWidget {
  const _PmProjectDetailPage({
    required this.projectId,
    required this.currentUser,
  });

  final String projectId;
  final AppUser currentUser;

  @override
  ConsumerState<_PmProjectDetailPage> createState() =>
      _PmProjectDetailPageState();
}

class _PmProjectDetailPageState extends ConsumerState<_PmProjectDetailPage> {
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

  Future<void> _openModuleForm(
    ProjectRecord project,
    List<AppUser> developers, {
    ProjectModuleRecord? existing,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ModuleFormDialog(
        project: project,
        developers: developers,
        currentUser: widget.currentUser,
        existing: existing,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Module updated.' : 'Module created.',
        ),
      ),
    );
  }

  Future<void> _assignDeveloperDialog(
    ProjectRecord project,
    ProjectModuleRecord module,
    List<AppUser> developers,
  ) async {
    if (developers.isEmpty) {
      _toast(
        'No active Developer accounts found. Ask Admin to create a Developer user first.',
        isError: true,
      );
      return;
    }
    String selectedId = developers.any((d) => d.uid == module.assignedDeveloperId)
        ? module.assignedDeveloperId
        : developers.first.uid;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Assign Developer — ${module.title}'),
          content: SizedBox(
            width: 420,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: selectedId,
              decoration: const InputDecoration(labelText: 'Select Developer *'),
              items: [
                for (final d in developers)
                  DropdownMenuItem(
                    value: d.uid,
                    child: Text(
                      '${d.name} (${d.email})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setLocal(() => selectedId = v);
              },
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Assign Developer'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final dev = developers.firstWhere((d) => d.uid == selectedId);
    try {
      await ref.read(bdmServiceProvider).saveModule(
            existingId: module.id,
            project: project,
            title: module.title,
            description: module.description,
            instructions: module.instructions,
            developer: dev,
            deadline: module.deadline,
            actor: widget.currentUser,
          );
      _toast('Module "${module.title}" assigned to ${dev.name}.');
    } catch (e) {
      _toast('Failed to assign developer: $e', isError: true);
    }
  }

  Future<void> _reviewModule(
    ProjectModuleRecord module, {
    required bool approve,
  }) async {
    final notesCtrl = TextEditingController();
    int selectedRating = 5;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            approve
                ? 'Approve Module: ${module.title}'
                : 'Send Corrections: ${module.title}',
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Developer: ${module.assignedDeveloperName}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (module.submissionNotes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Developer Notes: ${module.submissionNotes}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
                if (approve) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Developer Rating *',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      for (var star = 1; star <= 5; star++)
                        IconButton(
                          tooltip: '$star Star${star > 1 ? 's' : ''}',
                          onPressed: () =>
                              setLocal(() => selectedRating = star),
                          icon: Icon(
                            star <= selectedRating
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: const Color(0xFFF59E0B),
                            size: 28,
                          ),
                        ),
                      const SizedBox(width: 8),
                      Text(
                        '$selectedRating / 5',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: approve
                        ? 'Approval Notes (Optional)'
                        : 'Correction Instructions *',
                    hintText: approve
                        ? 'e.g. Tested and meets requirements'
                        : 'Specify what needs to be fixed before resubmission',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: approve ? AppTheme.success : AppTheme.danger,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(approve ? 'Approve Module' : 'Send Corrections'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) {
      notesCtrl.dispose();
      return;
    }
    try {
      await ref.read(bdmServiceProvider).reviewModule(
            module: module,
            approve: approve,
            feedbackNotes: notesCtrl.text,
            rating: approve ? selectedRating : null,
            pm: widget.currentUser,
          );
      _toast(
        approve
            ? 'Module "${module.title}" approved ($selectedRating/5 stars).'
            : 'Correction request sent to ${module.assignedDeveloperName}.',
      );
    } on BdmServiceException catch (e) {
      _toast(e.message, isError: true);
    } catch (e) {
      _toast('Failed to review module: $e', isError: true);
    } finally {
      notesCtrl.dispose();
    }
  }

  Future<void> _deleteModule(ProjectModuleRecord module) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Module',
      message: 'Delete module "${module.title}" from ${module.projectName}?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref
          .read(bdmServiceProvider)
          .deleteModule(module, widget.currentUser);
      _toast('Module "${module.title}" deleted.');
    } catch (e) {
      _toast('Failed to delete module: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects =
        ref.watch(projectsStreamProvider).value ?? const <ProjectRecord>[];
    final project = projects.cast<ProjectRecord?>().firstWhere(
          (p) => p?.id == widget.projectId,
          orElse: () => null,
        );
    final modules = (ref.watch(projectModulesStreamProvider).value ??
            const <ProjectModuleRecord>[])
        .where((m) => m.projectId == widget.projectId)
        .toList();
    final allDevelopers =
        ref.watch(developersProvider).value ?? const <AppUser>[];
    final developers = allDevelopers
        .where((d) => d.managerId == widget.currentUser.uid)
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
                          'Client: ${project.clientName} • Originating BDM: ${project.createdByName}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  StatusBadge(
                    label: project.effectiveStatus(modules).label,
                    color: project.effectiveStatus(modules).color,
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () => _openModuleForm(project, developers),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Module'),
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
                          _InfoChip('Client', project.clientName),
                          if (project.clientPhone.isNotEmpty)
                            _InfoChip('Phone', project.clientPhone),
                          if (project.clientEmail.isNotEmpty)
                            _InfoChip('Email', project.clientEmail),
                          if ((project.requirementTitle ?? '').isNotEmpty)
                            _InfoChip(
                              'Linked Requirement',
                              project.requirementTitle!,
                            ),
                          _InfoChip(
                            'Target Date',
                            project.targetEndDate != null
                                ? AppFormatters.date(project.targetEndDate!)
                                : 'Not set',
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

                    // Modules section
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
                              TextButton.icon(
                                onPressed: () =>
                                    _openModuleForm(project, developers),
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: const Text('Assign Module'),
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
                                    'Add modules and assign each module to a Developer.',
                              ),
                            )
                          else
                            for (final m in modules)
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
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        StatusBadge(
                                          label: m.displayStatusLabel,
                                          color: m.displayStatusColor,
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
                                              borderRadius:
                                                  BorderRadius.circular(12),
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
                                    const SizedBox(height: 6),
                                    Text(
                                      'Developer: ${m.assignedDeveloperName} • Progress: ${m.progressPercent}%'
                                      '${m.deadline != null ? ' • Deadline: ${AppFormatters.date(m.deadline!)}' : ''}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                    if (m.requirementPoints.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      for (var idx = 0;
                                          idx < m.requirementPoints.length;
                                          idx++)
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 3),
                                          child: Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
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
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                    if (m.submissionNotes.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        'Developer Submission: ${m.submissionNotes}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppTheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                    if (m.correctionNotes.isNotEmpty &&
                                        m.status ==
                                            ProjectModuleStatus
                                                .correctionNeeded) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        'Correction Requested: ${m.correctionNotes}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppTheme.danger,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        if (m.status ==
                                            ProjectModuleStatus.submitted) ...[
                                          ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: AppTheme.success,
                                            ),
                                            onPressed: () => _reviewModule(
                                              m,
                                              approve: true,
                                            ),
                                            icon: const Icon(
                                              Icons.verified_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Approve'),
                                          ),
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: AppTheme.danger,
                                            ),
                                            onPressed: () => _reviewModule(
                                              m,
                                              approve: false,
                                            ),
                                            icon: const Icon(
                                              Icons.rate_review_outlined,
                                              size: 16,
                                            ),
                                            label: const Text(
                                              'Send Corrections',
                                            ),
                                          ),
                                        ],
                                        if (m.status !=
                                            ProjectModuleStatus.approved) ...[
                                          OutlinedButton.icon(
                                            onPressed: () =>
                                                _assignDeveloperDialog(
                                              project,
                                              m,
                                              developers,
                                            ),
                                            icon: const Icon(
                                              Icons.person_add_alt_1_outlined,
                                              size: 16,
                                            ),
                                            label: Text(
                                              m.assignedDeveloperId.isEmpty
                                                  ? 'Assign Developer'
                                                  : 'Reassign Developer',
                                            ),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () => _openModuleForm(
                                              project,
                                              developers,
                                              existing: m,
                                            ),
                                            icon: const Icon(
                                              Icons.edit_outlined,
                                              size: 16,
                                            ),
                                            label: const Text('Edit'),
                                          ),
                                        ],
                                        OutlinedButton.icon(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: AppTheme.danger,
                                          ),
                                          onPressed: () => _deleteModule(m),
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('Delete'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Project Activity History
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
                          const Text(
                            'Project Activity History',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Divider(),
                          if (project.activityHistory.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                'No activity recorded yet.',
                                style: TextStyle(color: AppTheme.textSecondary),
                              ),
                            )
                          else
                            for (final h
                                in project.activityHistory.reversed.take(20))
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(
                                  Icons.history_rounded,
                                  size: 18,
                                  color: AppTheme.primary,
                                ),
                                title: Text(
                                  h.action,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                                subtitle: Text(
                                  '${h.actorName} (${h.actorRole})'
                                  '${h.note.isNotEmpty ? ' • ${h.note}' : ''}'
                                  ' • ${AppFormatters.dateTime(h.timestamp)}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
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

class _InfoChip extends StatelessWidget {
  const _InfoChip(this.label, this.value);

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

class _PmProjectFormDialog extends ConsumerStatefulWidget {
  const _PmProjectFormDialog({
    required this.currentUser,
    this.existing,
    required this.requirements,
    required this.onSaved,
  });

  final AppUser currentUser;
  final ProjectRecord? existing;
  final List<RequirementRecord> requirements;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_PmProjectFormDialog> createState() =>
      _PmProjectFormDialogState();
}

class _PmProjectFormDialogState extends ConsumerState<_PmProjectFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _clientCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _descCtrl;

  late ProjectStatus _status;
  String? _reqId;
  DateTime? _targetEndDate;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _clientCtrl = TextEditingController(text: e?.clientName ?? '');
    _emailCtrl = TextEditingController(text: e?.clientEmail ?? '');
    _phoneCtrl = TextEditingController(text: e?.clientPhone ?? '');
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _status = e?.status ?? ProjectStatus.planning;
    _reqId = e?.requirementId;
    _targetEndDate = e?.targetEndDate;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _clientCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final matchedReq = widget.requirements
        .where((r) => r.id == _reqId)
        .cast<RequirementRecord?>()
        .firstOrNull;
    try {
      await ref.read(bdmServiceProvider).saveProject(
            existingId: widget.existing?.id,
            name: _nameCtrl.text,
            clientName: _clientCtrl.text,
            clientEmail: _emailCtrl.text,
            clientPhone: _phoneCtrl.text,
            status: _status,
            budget: widget.existing?.budget ?? 0,
            description: _descCtrl.text,
            actor: widget.currentUser,
            requirementId: matchedReq?.id,
            requirementTitle: matchedReq?.title,
            startDate: widget.existing?.startDate ?? DateTime.now(),
            targetEndDate: _targetEndDate,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on BdmServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save project: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Project' : 'Create Project'),
      content: SizedBox(
        width: 540,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                ],
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Project Name *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                if (widget.requirements.isNotEmpty) ...[
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: widget.requirements.any((r) => r.id == _reqId)
                        ? _reqId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Linked Requirement (Optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None'),
                      ),
                      for (final r in widget.requirements)
                        DropdownMenuItem<String?>(
                          value: r.id,
                          child: Text(
                            '${r.title} (${r.clientName})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() {
                        _reqId = v;
                        if (v != null && !_isEdit) {
                          final req = widget.requirements.firstWhere(
                            (r) => r.id == v,
                          );
                          if (_clientCtrl.text.trim().isEmpty) {
                            _clientCtrl.text = req.clientName;
                          }
                          if (_emailCtrl.text.trim().isEmpty) {
                            _emailCtrl.text = req.clientEmail;
                          }
                          if (_phoneCtrl.text.trim().isEmpty) {
                            _phoneCtrl.text = req.clientPhone;
                          }
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _clientCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Client Name *'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _phoneCtrl,
                        decoration: const InputDecoration(labelText: 'Phone'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ProjectStatus>(
                        isExpanded: true,
                        initialValue: _status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: [
                          for (final s in ProjectStatus.values)
                            DropdownMenuItem(
                              value: s,
                              child: Text(s.label, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _targetEndDate ??
                                DateTime.now().add(const Duration(days: 30)),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(() => _targetEndDate = picked);
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Target Deadline',
                            suffixIcon:
                                Icon(Icons.calendar_today_outlined, size: 16),
                          ),
                          child: Text(
                            _targetEndDate != null
                                ? AppFormatters.date(_targetEndDate!)
                                : 'Select date',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Saving...' : 'Save Project'),
        ),
      ],
    );
  }
}

class _ModuleFormDialog extends ConsumerStatefulWidget {
  const _ModuleFormDialog({
    required this.project,
    required this.developers,
    required this.currentUser,
    this.existing,
    required this.onSaved,
  });

  final ProjectRecord project;
  final List<AppUser> developers;
  final AppUser currentUser;
  final ProjectModuleRecord? existing;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_ModuleFormDialog> createState() => _ModuleFormDialogState();
}

class _ModuleFormDialogState extends ConsumerState<_ModuleFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final List<TextEditingController> _pointCtrls;
  late final TextEditingController _instCtrl;
  String? _developerId;
  DateTime? _deadline;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    final existingPoints = (e?.description ?? '')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    _pointCtrls = existingPoints.isNotEmpty
        ? existingPoints.map((p) => TextEditingController(text: p)).toList()
        : [TextEditingController()];
    _instCtrl = TextEditingController(text: e?.instructions ?? '');
    _developerId = e != null &&
            widget.developers.any((d) => d.uid == e.assignedDeveloperId)
        ? e.assignedDeveloperId
        : null;
    _deadline = e?.deadline;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    for (final c in _pointCtrls) {
      c.dispose();
    }
    _instCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final dev = _developerId == null
        ? null
        : widget.developers
            .where((d) => d.uid == _developerId)
            .cast<AppUser?>()
            .firstOrNull;
    final joinedPoints = _pointCtrls
        .map((c) => c.text.trim())
        .where((p) => p.isNotEmpty)
        .join('\n');
    try {
      await ref.read(bdmServiceProvider).saveModule(
            existingId: widget.existing?.id,
            project: widget.project,
            title: _titleCtrl.text,
            description: joinedPoints,
            instructions: _instCtrl.text,
            developer: dev,
            deadline: _deadline,
            actor: widget.currentUser,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on BdmServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save module: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _isEdit
            ? 'Edit Module — ${widget.project.name}'
            : 'Add Module — ${widget.project.name}',
      ),
      content: SizedBox(
        width: 500,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                ],
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(labelText: 'Module Title *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: widget.developers
                                .any((d) => d.uid == _developerId)
                            ? _developerId
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Assign Developer (Optional)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              'Unassigned (Assign later)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final d in widget.developers)
                            DropdownMenuItem<String?>(
                              value: d.uid,
                              child: Text(
                                '${d.name} (${d.email})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _developerId = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _deadline ??
                                DateTime.now().add(const Duration(days: 7)),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(() => _deadline = picked);
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Deadline (Optional)',
                            suffixIcon:
                                Icon(Icons.calendar_today_outlined, size: 16),
                          ),
                          child: Text(
                            _deadline != null
                                ? AppFormatters.date(_deadline!)
                                : 'Select date',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text(
                      'Module Points & Requirements',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => setState(
                        () => _pointCtrls.add(TextEditingController()),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Point'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                for (var i = 0; i < _pointCtrls.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _pointCtrls[i],
                            decoration: InputDecoration(
                              labelText: 'Point ${i + 1}',
                              hintText: 'Enter module requirement point...',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove Point',
                          onPressed: _pointCtrls.length > 1
                              ? () => setState(() {
                                    _pointCtrls[i].dispose();
                                    _pointCtrls.removeAt(i);
                                  })
                              : null,
                          icon: const Icon(
                            Icons.remove_circle_outline,
                            size: 18,
                            color: AppTheme.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _instCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Developer Instructions (Optional)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Saving...' : 'Save Module'),
        ),
      ],
    );
  }
}
