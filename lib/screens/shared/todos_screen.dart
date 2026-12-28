import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/todo_model.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/todo_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class TodosScreen extends ConsumerStatefulWidget {
  const TodosScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<TodosScreen> createState() => _TodosScreenState();
}

class _TodosScreenState extends ConsumerState<TodosScreen> {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
  TodoStatus? _statusFilter;
  TodoPriority? _priorityFilter;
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

  Future<void> _openForm({TodoRecord? existing}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _TodoFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Task updated in Firestore.' : 'Task created in Firestore.',
        ),
      ),
    );
  }

  Future<void> _deleteTodo(TodoRecord todo) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Task',
      message: 'Permanently delete task "${todo.title}" from Firestore?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(todoServiceProvider).deleteTodo(todo.id);
      _toast('Task "${todo.title}" deleted.');
    } catch (e) {
      _toast('Failed to delete task: $e', isError: true);
    }
  }

  Future<void> _toggleStatus(TodoRecord todo) async {
    try {
      await ref.read(todoServiceProvider).toggleStatus(todo);
    } catch (e) {
      _toast('Failed to update task: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final todosAsync = ref.watch(todosStreamProvider);

    return todosAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load To Do List',
        message: '$err',
      ),
      data: (todos) {
        final pendingCount = todos.where((t) => !t.isCompleted).length;
        final overdueCount = todos.where((t) => t.isOverdue).length;
        final completedCount = todos.where((t) => t.isCompleted).length;

        final filtered = todos.where((t) {
          final q = _search.trim().toLowerCase();
          final matchesSearch = q.isEmpty ||
              t.title.toLowerCase().contains(q) ||
              t.description.toLowerCase().contains(q);
          final matchesStatus =
              _statusFilter == null || t.status == _statusFilter;
          final matchesPriority =
              _priorityFilter == null || t.priority == _priorityFilter;
          return matchesSearch && matchesStatus && matchesPriority;
        }).toList();

        final totalPages =
            (filtered.length / _rowsPerPage).ceil().clamp(1, 9999);
        final safePage = _currentPage.clamp(0, totalPages - 1);
        final pageItems =
            filtered.skip(safePage * _rowsPerPage).take(_rowsPerPage).toList();

        return Padding(
          padding: const EdgeInsets.all(AppTheme.pagePadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 900 ? 4 : 2;
                  final w = (constraints.maxWidth - (16 * (cols - 1))) / cols;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Total Tasks',
                          value: '${todos.length}',
                          icon: Icons.checklist_rounded,
                          accentColor: AppTheme.primary,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Pending Tasks',
                          value: '$pendingCount',
                          icon: Icons.pending_actions_rounded,
                          accentColor: AppTheme.warning,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Overdue Tasks',
                          value: '$overdueCount',
                          icon: Icons.warning_amber_rounded,
                          accentColor: AppTheme.danger,
                        ),
                      ),
                      SizedBox(
                        width: w,
                        child: StatCard(
                          title: 'Completed',
                          value: '$completedCount',
                          icon: Icons.task_alt_rounded,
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
                      width: 240,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() {
                          _search = v;
                          _currentPage = 0;
                        }),
                        decoration: InputDecoration(
                          hintText: 'Search tasks...',
                          prefixIcon:
                              const Icon(Icons.search_rounded, size: 19),
                          suffixIcon: _search.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _search = '');
                                  },
                                  icon:
                                      const Icon(Icons.clear_rounded, size: 18),
                                )
                              : null,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 170,
                      child: DropdownButtonFormField<TodoStatus?>(
                        isExpanded: true,
                        initialValue: _statusFilter,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: [
                          const DropdownMenuItem<TodoStatus?>(
                            value: null,
                            child: Text(
                              'All Statuses',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final s in TodoStatus.values)
                            DropdownMenuItem(
                              value: s,
                              child:
                                  Text(s.label, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _statusFilter = v;
                          _currentPage = 0;
                        }),
                      ),
                    ),
                    SizedBox(
                      width: 170,
                      child: DropdownButtonFormField<TodoPriority?>(
                        isExpanded: true,
                        initialValue: _priorityFilter,
                        decoration:
                            const InputDecoration(labelText: 'Priority'),
                        items: [
                          const DropdownMenuItem<TodoPriority?>(
                            value: null,
                            child: Text(
                              'All Priorities',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          for (final p in TodoPriority.values)
                            DropdownMenuItem(
                              value: p,
                              child:
                                  Text(p.label, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _priorityFilter = v;
                          _currentPage = 0;
                        }),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _openForm(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Task'),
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
                  child: filtered.isEmpty
                      ? EmptyState(
                          icon: Icons.checklist_rtl_rounded,
                          title: todos.isEmpty
                              ? 'No tasks yet'
                              : 'No matching tasks',
                          message: todos.isEmpty
                              ? 'Create your first task with priority and due date.'
                              : 'Try clearing your search or filters.',
                          action: ElevatedButton.icon(
                            onPressed: () => _openForm(),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add Task'),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: FullWidthTableContainer(
                                minWidth: 900,
                                child: DataTable(
                                      headingRowColor: WidgetStateProperty.all(
                                        AppTheme.surfaceSubtle,
                                      ),
                                      columns: const [
                                        DataColumn(label: Text('DONE')),
                                        DataColumn(label: Text('TASK')),
                                        DataColumn(label: Text('PRIORITY')),
                                        DataColumn(label: Text('DUE DATE')),
                                        DataColumn(label: Text('STATUS')),
                                        DataColumn(label: Text('ACTIONS')),
                                      ],
                                      rows: [
                                        for (final t in pageItems)
                                          DataRow(
                                            cells: [
                                              DataCell(
                                                Checkbox(
                                                  value: t.isCompleted,
                                                  onChanged: (_) =>
                                                      _toggleStatus(t),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  t.title,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                    decoration: t.isCompleted
                                                        ? TextDecoration
                                                            .lineThrough
                                                        : null,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                StatusBadge(
                                                  label: t.priority.label,
                                                  color: t.priority.color,
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  AppFormatters.date(t.dueDate),
                                                  style: TextStyle(
                                                    color: t.isOverdue
                                                        ? AppTheme.danger
                                                        : AppTheme.textPrimary,
                                                    fontWeight: t.isOverdue
                                                        ? FontWeight.w700
                                                        : FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                StatusBadge(
                                                  label: t.isOverdue
                                                      ? 'Overdue'
                                                      : t.status.label,
                                                  color: t.isOverdue
                                                      ? AppTheme.danger
                                                      : t.status.color,
                                                ),
                                              ),
                                              DataCell(
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    IconButton(
                                                      tooltip: 'Edit Task',
                                                      onPressed: () =>
                                                          _openForm(
                                                        existing: t,
                                                      ),
                                                      icon: const Icon(
                                                        Icons.edit_outlined,
                                                        size: 19,
                                                      ),
                                                    ),
                                                    IconButton(
                                                      tooltip: 'Delete Task',
                                                      onPressed: () =>
                                                          _deleteTodo(t),
                                                      icon: const Icon(
                                                        Icons
                                                            .delete_outline_rounded,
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
                              onPageChanged: (p) =>
                                  setState(() => _currentPage = p),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TodoFormDialog extends ConsumerStatefulWidget {
  const _TodoFormDialog({
    required this.currentUser,
    this.existing,
    required this.onSaved,
  });

  final AppUser currentUser;
  final TodoRecord? existing;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_TodoFormDialog> createState() => _TodoFormDialogState();
}

class _TodoFormDialogState extends ConsumerState<_TodoFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late TodoPriority _priority;
  late TodoStatus _status;
  late DateTime _dueDate;
  String? _projectId;
  String? _projectName;
  String? _moduleId;
  String? _moduleName;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;
  bool get _isMediaRole =>
      widget.currentUser.role == UserRole.mediaManager ||
      widget.currentUser.role == UserRole.mediaTeamMember;
  bool get _isTechRole =>
      widget.currentUser.role == UserRole.projectManager ||
      widget.currentUser.role == UserRole.developer ||
      _isMediaRole;

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _titleCtrl = TextEditingController(text: t?.title ?? '');
    _descCtrl = TextEditingController(text: t?.description ?? '');
    _priority = t?.priority ?? TodoPriority.medium;
    _status = t?.status ?? TodoStatus.pending;
    _dueDate = t?.dueDate ?? DateTime.now();
    _projectId = t?.projectId;
    _projectName = t?.projectName;
    _moduleId = t?.moduleId;
    _moduleName = t?.moduleName;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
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
      final svc = ref.read(todoServiceProvider);
      if (_isEdit) {
        await svc.updateTodo(
          id: widget.existing!.id,
          title: _titleCtrl.text,
          description: _descCtrl.text,
          priority: _priority,
          dueDate: _dueDate,
          status: _status,
          projectId: _projectId,
          projectName: _projectName,
          moduleId: _moduleId,
          moduleName: _moduleName,
        );
      } else {
        await svc.addTodo(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          priority: _priority,
          dueDate: _dueDate,
          owner: widget.currentUser,
          projectId: _projectId,
          projectName: _projectName,
          moduleId: _moduleId,
          moduleName: _moduleName,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on TodoServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save task: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Task' : 'Add Task'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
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
                decoration: const InputDecoration(labelText: 'Task Title'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<TodoPriority>(
                      isExpanded: true,
                      initialValue: _priority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: [
                        for (final p in TodoPriority.values)
                          DropdownMenuItem(
                            value: p,
                            child:
                                Text(p.label, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _priority = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _dueDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) setState(() => _dueDate = picked);
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Due Date',
                          suffixIcon:
                              Icon(Icons.calendar_today_outlined, size: 17),
                        ),
                        child: Text(AppFormatters.date(_dueDate)),
                      ),
                    ),
                  ),
                ],
              ),
              if (_isEdit) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<TodoStatus>(
                  isExpanded: true,
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: [
                    for (final s in TodoStatus.values)
                      DropdownMenuItem(
                        value: s,
                        child: Text(s.label, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _status = v);
                  },
                ),
              ],
              if (_isTechRole) ...[
                const SizedBox(height: 12),
                Consumer(
                  builder: (context, ref, _) {
                    final projects = (_isMediaRole
                            ? ref.watch(mediaProjectsStreamProvider).value
                            : ref.watch(projectsStreamProvider).value) ??
                        const [];
                    final modules = (_isMediaRole
                            ? ref.watch(mediaModulesStreamProvider).value
                            : ref.watch(projectModulesStreamProvider).value) ??
                        const [];
                    return Column(
                      children: [
                        DropdownButtonFormField<String?>(
                          isExpanded: true,
                          initialValue: projects.any((p) => p.id == _projectId)
                              ? _projectId
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Linked Project (Optional)',
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('None'),
                            ),
                            for (final p in projects)
                              DropdownMenuItem<String?>(
                                value: p.id,
                                child: Text(
                                  p.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            setState(() {
                              _projectId = v;
                              _projectName = v == null
                                  ? null
                                  : projects
                                      .firstWhere((p) => p.id == v)
                                      .name;
                              _moduleId = null;
                              _moduleName = null;
                            });
                          },
                        ),
                        if ((widget.currentUser.role == UserRole.developer ||
                                widget.currentUser.role ==
                                    UserRole.mediaTeamMember) &&
                            modules.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String?>(
                            isExpanded: true,
                            initialValue:
                                modules.any((m) => m.id == _moduleId)
                                    ? _moduleId
                                    : null,
                            decoration: const InputDecoration(
                              labelText: 'Linked Module (Optional)',
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('None'),
                              ),
                              for (final m in modules.where(
                                (m) =>
                                    _projectId == null ||
                                    m.projectId == _projectId,
                              ))
                                DropdownMenuItem<String?>(
                                  value: m.id,
                                  child: Text(
                                    '${m.title} (${m.projectName})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) {
                              setState(() {
                                _moduleId = v;
                                _moduleName = v == null
                                    ? null
                                    : modules
                                        .firstWhere((m) => m.id == v)
                                        .title;
                              });
                            },
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (Optional)',
                ),
              ),
            ],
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
          child: Text(_submitting ? 'Saving...' : 'Save Task'),
        ),
      ],
    );
  }
}
