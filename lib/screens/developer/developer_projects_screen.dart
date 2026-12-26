import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/bdm_service.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class DeveloperProjectsScreen extends ConsumerStatefulWidget {
  const DeveloperProjectsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<DeveloperProjectsScreen> createState() =>
      _DeveloperProjectsScreenState();
}

class _DeveloperProjectsScreenState
    extends ConsumerState<DeveloperProjectsScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  ProjectModuleStatus? _statusFilter;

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

  Future<void> _openModuleWorkspace(
    ProjectModuleRecord module,
    ProjectRecord? project,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeveloperModuleDialog(
        module: module,
        project: project,
        developer: widget.currentUser,
        onUpdated: (msg) => _toast(msg),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modulesAsync = ref.watch(projectModulesStreamProvider);
    final projects =
        ref.watch(projectsStreamProvider).value ?? const <ProjectRecord>[];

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
          // Strict client-side guard in addition to Firestore query/rules
          final myModules = allModules
              .where((m) => m.assignedDeveloperId == widget.currentUser.uid)
              .toList();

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

          final filtered = myModules.where((m) {
            final q = _search.trim().toLowerCase();
            final matchesSearch = q.isEmpty ||
                m.title.toLowerCase().contains(q) ||
                m.projectName.toLowerCase().contains(q) ||
                m.clientName.toLowerCase().contains(q);
            final matchesStatus =
                _statusFilter == null || m.status == _statusFilter;
            return matchesSearch && matchesStatus;
          }).toList();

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
                          icon: Icons.code_rounded,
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
                          title: 'Pending PM Review',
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
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: 'Search module, project, client...',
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
                      width: 200,
                      child: DropdownButtonFormField<ProjectModuleStatus?>(
                        isExpanded: true,
                        initialValue: _statusFilter,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: [
                          const DropdownMenuItem<ProjectModuleStatus?>(
                            value: null,
                            child: Text('All Statuses',
                                overflow: TextOverflow.ellipsis),
                          ),
                          for (final s in ProjectModuleStatus.values)
                            DropdownMenuItem(
                              value: s,
                              child: Text(s.label,
                                  overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) => setState(() => _statusFilter = v),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: filtered.isEmpty
                    ? const EmptyState(
                        icon: Icons.code_off_rounded,
                        title: 'No assigned modules found',
                        message:
                            'Modules assigned to you by the Project Manager will appear here.',
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final m = filtered[index];
                          final project = projects
                              .cast<ProjectRecord?>()
                              .firstWhere(
                                (p) => p?.id == m.projectId,
                                orElse: () => null,
                              );
                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.surface,
                              borderRadius:
                                  BorderRadius.circular(AppTheme.cardRadius),
                              border: Border.all(
                                color: m.status ==
                                        ProjectModuleStatus.correctionNeeded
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            m.title,
                                            style: const TextStyle(
                                              fontSize: 15.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Project: ${m.projectName} • Client: ${m.clientName}',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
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
                                if (m.requirementPoints.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  for (var idx = 0;
                                      idx < m.requirementPoints.length;
                                      idx++)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 4),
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
                                                height: 1.35,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                                if (m.status ==
                                        ProjectModuleStatus.correctionNeeded &&
                                    m.correctionNotes.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color:
                                          AppTheme.danger.withValues(alpha: 0.08),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppTheme.danger
                                            .withValues(alpha: 0.3),
                                      ),
                                    ),
                                    child: Text(
                                      'PM Correction Request: ${m.correctionNotes}',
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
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
                                            borderRadius:
                                                BorderRadius.circular(6),
                                            child: LinearProgressIndicator(
                                              value: (m.progressPercent / 100)
                                                  .clamp(0.0, 1.0),
                                              minHeight: 6,
                                              backgroundColor:
                                                  AppTheme.surfaceSubtle,
                                              color: m.status.color,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    ElevatedButton.icon(
                                      onPressed: () =>
                                          _openModuleWorkspace(m, project),
                                      icon: Icon(
                                        m.status ==
                                                ProjectModuleStatus
                                                    .correctionNeeded
                                            ? Icons.build_outlined
                                            : Icons.open_in_new_rounded,
                                        size: 16,
                                      ),
                                      label: Text(
                                        m.status == ProjectModuleStatus.approved
                                            ? 'View Details'
                                            : (m.status ==
                                                    ProjectModuleStatus
                                                        .correctionNeeded
                                                ? 'Fix & Resubmit'
                                                : 'Open Workspace'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DeveloperModuleDialog extends ConsumerStatefulWidget {
  const _DeveloperModuleDialog({
    required this.module,
    required this.project,
    required this.developer,
    required this.onUpdated,
  });

  final ProjectModuleRecord module;
  final ProjectRecord? project;
  final AppUser developer;
  final ValueChanged<String> onUpdated;

  @override
  ConsumerState<_DeveloperModuleDialog> createState() =>
      _DeveloperModuleDialogState();
}

class _DeveloperModuleDialogState
    extends ConsumerState<_DeveloperModuleDialog> {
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
      await ref.read(bdmServiceProvider).updateDeveloperModule(
            module: widget.module,
            nextStatus: submitForReview
                ? ProjectModuleStatus.submitted
                : ProjectModuleStatus.inProgress,
            progressPercent: submitForReview ? 100 : _progress.round(),
            submissionNotes: _notesCtrl.text,
            developer: widget.developer,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onUpdated(
          submitForReview
              ? 'Module submitted to Project Manager for review.'
              : 'Module progress saved.',
        );
      }
    } on BdmServiceException catch (e) {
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
                  'PM Instructions',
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
                        'Project Manager Correction Instructions',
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
                        'Summarize completed work, fixes, or verification notes...',
                  ),
                ),
              ] else ...[
                Text(
                  m.status == ProjectModuleStatus.approved
                      ? 'This module has been approved by ${m.approvedByName}'
                          '${m.developerRating != null ? ' • Rating: ${m.developerRating}/5 ★' : ''}.'
                      : 'This module is currently awaiting Project Manager review.',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: m.status.color,
                  ),
                ),
                if (m.status == ProjectModuleStatus.approved &&
                    m.effectiveApprovalNotes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'PM Approval Note: ${m.effectiveApprovalNotes}',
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
