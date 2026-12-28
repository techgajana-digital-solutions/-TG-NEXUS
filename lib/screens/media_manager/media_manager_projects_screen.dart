import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/providers/notification_providers.dart';
import 'package:tg_nexus/services/media_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/notifications_panel.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class MediaManagerProjectsScreen extends ConsumerStatefulWidget {
  const MediaManagerProjectsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<MediaManagerProjectsScreen> createState() =>
      _MediaManagerProjectsScreenState();
}

class _MediaManagerProjectsScreenState
    extends ConsumerState<MediaManagerProjectsScreen> {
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
    required List<RequirementRecord> requirements,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MediaProjectFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        requirements: requirements,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Project updated.' : 'Project created.',
        ),
      ),
    );
  }

  Future<void> _openProjectDetails(ProjectRecord project) async {
    markSectionSeenSafely(
      context,
      widget.currentUser.uid,
      'mm_project_${project.id}',
    );
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _MediaProjectDetailPage(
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
      message:
          'Permanently delete media project "${project.name}" from Firestore?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(mediaServiceProvider).deleteProject(project.id);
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
    final seenAt = readTimes['mm_project_${p.id}'];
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
    final projectsAsync = ref.watch(mediaProjectsStreamProvider);
    final reqs = (ref.watch(requirementsStreamProvider).value ??
            const <RequirementRecord>[])
        .where((r) => r.targetDepartment == 'media')
        .toList();
    final modules = ref.watch(mediaModulesStreamProvider).value ??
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
                      hintText: 'Search project, client, creator...',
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
                        child: Text('All Statuses',
                            overflow: TextOverflow.ellipsis),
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
                  title: 'Unable to load media projects',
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
                      title: 'No media projects found',
                      message:
                          'Create a media project or add modules to get started.',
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
                              DataColumn(label: Text('CREATED BY')),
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

class _MediaProjectDetailPage extends ConsumerStatefulWidget {
  const _MediaProjectDetailPage({
    required this.projectId,
    required this.currentUser,
  });

  final String projectId;
  final AppUser currentUser;

  @override
  ConsumerState<_MediaProjectDetailPage> createState() =>
      _MediaProjectDetailPageState();
}

class _MediaProjectDetailPageState
    extends ConsumerState<_MediaProjectDetailPage> {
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
    List<AppUser> members, {
    ProjectModuleRecord? existing,
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MediaModuleFormDialog(
        project: project,
        members: members,
        currentUser: widget.currentUser,
        existing: existing,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Module updated.' : 'Module created.',
        ),
      ),
    );
  }

  Future<void> _assignMemberDialog(
    ProjectRecord project,
    ProjectModuleRecord module,
    List<AppUser> members,
  ) async {
    if (members.isEmpty) {
      _toast(
        'No active Media Team Members assigned to your team. Ask Admin to assign members first.',
        isError: true,
      );
      return;
    }
    String selectedId = members.any((d) => d.uid == module.assignedDeveloperId)
        ? module.assignedDeveloperId
        : members.first.uid;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Assign Media Member — ${module.title}'),
          content: SizedBox(
            width: 420,
            child: DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: selectedId,
              decoration:
                  const InputDecoration(labelText: 'Select Media Member *'),
              items: [
                for (final d in members)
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
              child: const Text('Assign Member'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final member = members.firstWhere((d) => d.uid == selectedId);
    try {
      await ref.read(mediaServiceProvider).saveModule(
            existingId: module.id,
            project: project,
            title: module.title,
            description: module.description,
            instructions: module.instructions,
            member: member,
            deadline: module.deadline,
            actor: widget.currentUser,
          );
      _toast('Module "${module.title}" assigned to ${member.name}.');
    } catch (e) {
      _toast('Failed to assign member: $e', isError: true);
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
                  'Media Member: ${module.assignedDeveloperName}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (module.submissionNotes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Submission Notes: ${module.submissionNotes}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
                if (approve) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Member Rating *',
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
              child: Text(approve ? 'Approve & Rate' : 'Send Corrections'),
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
      await ref.read(mediaServiceProvider).reviewModule(
            module: module,
            approve: approve,
            feedbackNotes: notesCtrl.text,
            rating: approve ? selectedRating : null,
            mediaManager: widget.currentUser,
          );
      _toast(
        approve
            ? 'Module "${module.title}" approved ($selectedRating/5).'
            : 'Correction request sent to ${module.assignedDeveloperName}.',
      );
    } on MediaServiceException catch (e) {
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
          .read(mediaServiceProvider)
          .deleteModule(module, widget.currentUser);
      _toast('Module "${module.title}" deleted.');
    } catch (e) {
      _toast('Failed to delete module: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projects =
        ref.watch(mediaProjectsStreamProvider).value ?? const <ProjectRecord>[];
    final project = projects.cast<ProjectRecord?>().firstWhere(
          (p) => p?.id == widget.projectId,
          orElse: () => null,
        );
    final modules = (ref.watch(mediaModulesStreamProvider).value ??
            const <ProjectModuleRecord>[])
        .where((m) => m.projectId == widget.projectId)
        .toList();
    final allMembers =
        ref.watch(mediaTeamMembersProvider).value ?? const <AppUser>[];
    final members = allMembers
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
                          'Client: ${project.clientName} • Created by: ${project.createdByName}',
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
                    onPressed: () => _openModuleForm(project, members),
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
                                    _openModuleForm(project, members),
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
                                    'Add modules and assign each module to a Media Team Member.',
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
                                      'Media Member: ${m.assignedDeveloperName} • Progress: ${m.progressPercent}%'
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
                                        'Member Submission: ${m.submissionNotes}',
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
                                                _assignMemberDialog(
                                              project,
                                              m,
                                              members,
                                            ),
                                            icon: const Icon(
                                              Icons.person_add_alt_1_outlined,
                                              size: 16,
                                            ),
                                            label: Text(
                                              m.assignedDeveloperId.isEmpty
                                                  ? 'Assign Member'
                                                  : 'Reassign Member',
                                            ),
                                          ),
                                          OutlinedButton.icon(
                                            onPressed: () => _openModuleForm(
                                              project,
                                              members,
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

class _MediaProjectFormDialog extends ConsumerStatefulWidget {
  const _MediaProjectFormDialog({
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
  ConsumerState<_MediaProjectFormDialog> createState() =>
      _MediaProjectFormDialogState();
}

class _MediaProjectFormDialogState
    extends ConsumerState<_MediaProjectFormDialog> {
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
      await ref.read(mediaServiceProvider).saveProject(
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
    } on MediaServiceException catch (e) {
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
      title: Text(_isEdit ? 'Edit Media Project' : 'Create Media Project'),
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
                              child: Text(s.label,
                                  overflow: TextOverflow.ellipsis),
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

class _MediaModuleFormDialog extends ConsumerStatefulWidget {
  const _MediaModuleFormDialog({
    required this.project,
    required this.members,
    required this.currentUser,
    this.existing,
    required this.onSaved,
  });

  final ProjectRecord project;
  final List<AppUser> members;
  final AppUser currentUser;
  final ProjectModuleRecord? existing;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_MediaModuleFormDialog> createState() =>
      _MediaModuleFormDialogState();
}

class _MediaModuleFormDialogState
    extends ConsumerState<_MediaModuleFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final List<TextEditingController> _pointCtrls;
  late final TextEditingController _instCtrl;
  String? _memberId;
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
    _memberId =
        e != null && widget.members.any((d) => d.uid == e.assignedDeveloperId)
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
    final member = _memberId == null
        ? null
        : widget.members
            .where((d) => d.uid == _memberId)
            .cast<AppUser?>()
            .firstOrNull;
    final joinedPoints = _pointCtrls
        .map((c) => c.text.trim())
        .where((p) => p.isNotEmpty)
        .join('\n');
    try {
      await ref.read(mediaServiceProvider).saveModule(
            existingId: widget.existing?.id,
            project: widget.project,
            title: _titleCtrl.text,
            description: joinedPoints,
            instructions: _instCtrl.text,
            member: member,
            deadline: _deadline,
            actor: widget.currentUser,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on MediaServiceException catch (e) {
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
                        initialValue: widget.members
                                .any((d) => d.uid == _memberId)
                            ? _memberId
                            : null,
                        decoration: const InputDecoration(
                          labelText: 'Assign Media Member (Optional)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text(
                              'Unassigned (Assign later)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final d in widget.members)
                            DropdownMenuItem<String?>(
                              value: d.uid,
                              child: Text(
                                '${d.name} (${d.email})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _memberId = v),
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
                    labelText: 'Member Instructions (Optional)',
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
