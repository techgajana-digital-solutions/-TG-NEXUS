import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/bdm_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/requirement_document_view.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class RequirementsScreen extends ConsumerStatefulWidget {
  const RequirementsScreen({
    super.key,
    required this.currentUser,
    this.isMedia = false,
  });

  final AppUser currentUser;
  final bool isMedia;

  @override
  ConsumerState<RequirementsScreen> createState() => _RequirementsScreenState();
}

class _RequirementsScreenState extends ConsumerState<RequirementsScreen> {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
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

  Future<void> _openForm({
    RequirementRecord? existing,
    List<ProjectRecord> projects = const [],
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _RequirementFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        projects: projects,
        isMedia: widget.isMedia,
        onSaved: (isEdit) => _toast(
          isEdit
              ? 'Requirement updated in Firestore.'
              : (widget.isMedia
                  ? 'Requirement submitted to Media Manager.'
                  : 'Requirement submitted to Project Manager.'),
        ),
      ),
    );
  }

  Future<void> _openDetails(RequirementRecord req) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 740,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        req.title,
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
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: RequirementDocumentView(
                    requirement: req,
                    statusLabel: 'Successfully Sent',
                    statusColor: AppTheme.success,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteReq(RequirementRecord req) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Requirement',
      message: 'Permanently delete requirement "${req.title}"?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(bdmServiceProvider).deleteRequirement(req.id);
      _toast('Requirement "${req.title}" deleted.');
    } catch (e) {
      _toast('Failed to delete requirement: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reqsAsync = ref.watch(requirementsStreamProvider);
    final projects = (widget.isMedia
            ? ref.watch(mediaProjectsStreamProvider).value
            : ref.watch(projectsStreamProvider).value) ??
        const <ProjectRecord>[];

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
                      hintText: 'Search requirement, client...',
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
                ElevatedButton.icon(
                  onPressed: () => _openForm(projects: projects),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Submit Requirement'),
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
              child: reqsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load requirements',
                  message: '$err',
                ),
                data: (reqs) {
                  final deptFiltered = reqs.where((r) => widget.isMedia
                      ? r.targetDepartment == 'media'
                      : r.targetDepartment != 'media');
                  final filtered = deptFiltered.where((r) {
                    final q = _search.trim().toLowerCase();
                    return q.isEmpty ||
                        r.title.toLowerCase().contains(q) ||
                        r.clientName.toLowerCase().contains(q) ||
                        r.companyName.toLowerCase().contains(q);
                  }).toList();

                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: Icons.description_rounded,
                      title: widget.isMedia
                          ? 'No media requirements submitted yet'
                          : 'No requirements submitted yet',
                      message: widget.isMedia
                          ? 'Submit a client requirement to share it with the Media Manager.'
                          : 'Submit a client requirement to share it with the Project Manager.',
                      action: ElevatedButton.icon(
                        onPressed: () => _openForm(projects: projects),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Submit Requirement'),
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
                          minWidth: 940,
                          child: DataTable(
                                headingRowColor: WidgetStateProperty.all(
                                  AppTheme.surfaceSubtle,
                                ),
                                columns: const [
                                  DataColumn(label: Text('REQUIREMENT')),
                                  DataColumn(label: Text('CLIENT')),
                                  DataColumn(label: Text('PROJECT')),
                                  DataColumn(label: Text('STATUS')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final r in pageItems)
                                    DataRow(
                                      cells: [
                                        DataCell(
                                          Text(
                                            r.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        DataCell(Text(r.clientName)),
                                        DataCell(
                                          Text(
                                            (r.projectName ?? '').isEmpty
                                                ? '—'
                                                : r.projectName!,
                                          ),
                                        ),
                                        DataCell(
                                          const StatusBadge(
                                            label: 'Successfully Sent',
                                            color: AppTheme.success,
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                tooltip: 'View Requirement',
                                                onPressed: () =>
                                                    _openDetails(r),
                                                icon: const Icon(
                                                  Icons.visibility_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Edit Requirement',
                                                onPressed: () => _openForm(
                                                  existing: r,
                                                  projects: projects,
                                                ),
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete Requirement',
                                                onPressed: () => _deleteReq(r),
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

class _RequirementFormDialog extends ConsumerStatefulWidget {
  const _RequirementFormDialog({
    required this.currentUser,
    this.existing,
    required this.projects,
    this.isMedia = false,
    required this.onSaved,
  });

  final AppUser currentUser;
  final RequirementRecord? existing;
  final List<ProjectRecord> projects;
  final bool isMedia;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_RequirementFormDialog> createState() =>
      _RequirementFormDialogState();
}

class _RequirementFormDialogState
    extends ConsumerState<_RequirementFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _clientCtrl;
  late final TextEditingController _companyCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final List<TextEditingController> _pointCtrls;
  late final TextEditingController _scopeCtrl;

  String? _projectId;
  String? _projectName;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _clientCtrl = TextEditingController(text: e?.clientName ?? '');
    _companyCtrl = TextEditingController(text: e?.companyName ?? '');
    _phoneCtrl = TextEditingController(text: e?.clientPhone ?? '');
    _emailCtrl = TextEditingController(text: e?.clientEmail ?? '');
    final existingPoints = (e?.description ?? '')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    _pointCtrls = existingPoints.isNotEmpty
        ? existingPoints.map((p) => TextEditingController(text: p)).toList()
        : [TextEditingController()];
    _scopeCtrl = TextEditingController(text: e?.scope ?? '');
    _projectId = e?.projectId;
    _projectName = e?.projectName;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _clientCtrl.dispose();
    _companyCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    for (final c in _pointCtrls) {
      c.dispose();
    }
    _scopeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    final joinedPoints = _pointCtrls
        .map((c) => c.text.trim())
        .where((p) => p.isNotEmpty)
        .join('\n');

    try {
      await ref.read(bdmServiceProvider).saveRequirement(
            existingId: widget.existing?.id,
            title: _titleCtrl.text,
            clientName: _clientCtrl.text,
            clientEmail: _emailCtrl.text,
            clientPhone: _phoneCtrl.text,
            companyName: _companyCtrl.text,
            description: joinedPoints,
            scope: _scopeCtrl.text,
            actor: widget.currentUser,
            projectId: _projectId,
            projectName: _projectName,
            targetDepartment: widget.isMedia ? 'media' : 'tech',
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on BdmServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save requirement: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        _isEdit
            ? 'Edit Requirement'
            : (widget.isMedia
                ? 'Submit Requirement to Media Manager'
                : 'Submit Requirement to PM'),
      ),
      content: SizedBox(
        width: 520,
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
                  decoration:
                      const InputDecoration(labelText: 'Requirement Title *'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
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
                        controller: _companyCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Company Name'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _phoneCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Client Phone'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _emailCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Client Email'),
                      ),
                    ),
                  ],
                ),
                if (widget.projects.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: widget.projects.any((p) => p.id == _projectId)
                        ? _projectId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Link Project (Optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None', overflow: TextOverflow.ellipsis),
                      ),
                      for (final p in widget.projects)
                        DropdownMenuItem<String?>(
                          value: p.id,
                          child: Text(p.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (id) {
                      setState(() {
                        _projectId = id;
                        _projectName = id == null
                            ? null
                            : widget.projects
                                .firstWhere((p) => p.id == id)
                                .name;
                      });
                    },
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text(
                      'Requirement Points',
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
                              hintText: 'Enter requirement point...',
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
                const SizedBox(height: 8),
                TextFormField(
                  controller: _scopeCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Expected Scope / Modules',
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
          child: Text(
            _submitting
                ? 'Submitting...'
                : (widget.isMedia
                    ? 'Submit to Media Manager'
                    : 'Submit to PM'),
          ),
        ),
      ],
    );
  }
}
