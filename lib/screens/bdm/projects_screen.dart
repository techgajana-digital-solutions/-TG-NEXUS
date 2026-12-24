import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/bdm_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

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
    ProjectRecord? existing,
    List<RequirementRecord> requirements = const [],
  }) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ProjectFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        requirements: requirements,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Project updated in Firestore.' : 'Project created.',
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

  @override
  Widget build(BuildContext context) {
    final projectsAsync = ref.watch(projectsStreamProvider);
    final reqs =
        ref.watch(requirementsStreamProvider).value ?? const <RequirementRecord>[];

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
                ElevatedButton.icon(
                  onPressed: () => _openForm(requirements: reqs),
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
                        p.clientName.toLowerCase().contains(q);
                    final matchesStatus =
                        _statusFilter == null || p.status == _statusFilter;
                    return matchesSearch && matchesStatus;
                  }).toList();

                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: Icons.folder_copy_rounded,
                      title: 'No projects found',
                      message:
                          'Create a project and link it to a client & requirement.',
                      action: ElevatedButton.icon(
                        onPressed: () => _openForm(requirements: reqs),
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
                          minWidth: 940,
                          child: DataTable(
                                headingRowColor: WidgetStateProperty.all(
                                  AppTheme.surfaceSubtle,
                                ),
                                columns: const [
                                  DataColumn(label: Text('PROJECT NAME')),
                                  DataColumn(label: Text('CLIENT')),
                                  DataColumn(label: Text('REQUIREMENT')),
                                  DataColumn(label: Text('BUDGET')),
                                  DataColumn(label: Text('STATUS')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final p in pageItems)
                                    DataRow(
                                      cells: [
                                        DataCell(
                                          Text(
                                            p.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        DataCell(Text(p.clientName)),
                                        DataCell(
                                          Text(
                                            (p.requirementTitle ?? '').isEmpty
                                                ? '—'
                                                : p.requirementTitle!,
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            AppFormatters.currency(p.budget),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          StatusBadge(
                                            label: p.status.label,
                                            color: p.status.color,
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                tooltip: 'Edit Project',
                                                onPressed: () => _openForm(
                                                  existing: p,
                                                  requirements: reqs,
                                                ),
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete Project',
                                                onPressed: () =>
                                                    _deleteProject(p),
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

class _ProjectFormDialog extends ConsumerStatefulWidget {
  const _ProjectFormDialog({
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
  ConsumerState<_ProjectFormDialog> createState() => _ProjectFormDialogState();
}

class _ProjectFormDialogState extends ConsumerState<_ProjectFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _clientCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _budgetCtrl;
  late final TextEditingController _descCtrl;

  late ProjectStatus _status;
  String? _reqId;
  String? _reqTitle;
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
    _budgetCtrl = TextEditingController(
      text: e != null ? e.budget.toStringAsFixed(0) : '0',
    );
    _descCtrl = TextEditingController(text: e?.description ?? '');
    _status = e?.status ?? ProjectStatus.planning;
    _reqId = e?.requirementId;
    _reqTitle = e?.requirementTitle;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _clientCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _budgetCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref.read(bdmServiceProvider).saveProject(
            existingId: widget.existing?.id,
            name: _nameCtrl.text,
            clientName: _clientCtrl.text,
            clientEmail: _emailCtrl.text,
            clientPhone: _phoneCtrl.text,
            status: _status,
            budget: double.tryParse(_budgetCtrl.text) ?? 0,
            description: _descCtrl.text,
            actor: widget.currentUser,
            requirementId: _reqId,
            requirementTitle: _reqTitle,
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
      title: Text(_isEdit ? 'Edit Project' : 'New Project'),
      content: SizedBox(
        width: 480,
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
                        controller: _phoneCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Client Phone'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _budgetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Budget (INR)',
                          prefixText: '₹ ',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<ProjectStatus>(
                        isExpanded: true,
                        initialValue: _status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: [
                          for (final s in ProjectStatus.values)
                            DropdownMenuItem(
                              value: s,
                              child:
                                  Text(s.label, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (widget.requirements.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    isExpanded: true,
                    initialValue: widget.requirements.any((r) => r.id == _reqId)
                        ? _reqId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Link Requirement (Optional)',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('None', overflow: TextOverflow.ellipsis),
                      ),
                      for (final r in widget.requirements)
                        DropdownMenuItem<String?>(
                          value: r.id,
                          child:
                              Text(r.title, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (id) {
                      setState(() {
                        _reqId = id;
                        _reqTitle = id == null
                            ? null
                            : widget.requirements
                                .firstWhere((r) => r.id == id)
                                .title;
                      });
                    },
                  ),
                ],
                const SizedBox(height: 12),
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
