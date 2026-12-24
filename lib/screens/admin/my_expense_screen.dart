import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/expense_categories.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/expense_record.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/expense_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class MyExpenseScreen extends ConsumerStatefulWidget {
  const MyExpenseScreen({super.key, required this.currentAdmin});

  final AppUser currentAdmin;

  @override
  ConsumerState<MyExpenseScreen> createState() => _MyExpenseScreenState();
}

class _MyExpenseScreenState extends ConsumerState<MyExpenseScreen> {
  static const int _rowsPerPage = 10;

  String? _selectedCategory;
  int _currentPage = 0;

  void _showSnackBar(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppTheme.danger : AppTheme.success,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openExpenseDialog({ExpenseRecord? existing}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ExpenseFormDialog(
        currentAdmin: widget.currentAdmin,
        existing: existing,
        onSaved: (isEdit) {
          _showSnackBar(
            isEdit
                ? 'Expense updated in Firestore.'
                : 'Expense added to Firestore.',
          );
        },
      ),
    );
  }

  Future<void> _deleteExpense(ExpenseRecord expense) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Expense',
      message:
          'Are you sure you want to delete "${expense.title}" (${AppFormatters.currency(expense.amount)})? This action cannot be undone.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;

    try {
      await ref.read(expenseServiceProvider).deleteExpense(expense.id);
      _showSnackBar('Expense "${expense.title}" deleted.');
    } catch (e) {
      _showSnackBar('Failed to delete expense: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final expensesAsync = ref.watch(expensesStreamProvider);
    final categoriesAsync = ref.watch(expenseCategoriesStreamProvider);

    return expensesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Failed to load expenses',
        message: '$err',
      ),
      data: (expenses) {
        final storedCats =
            categoriesAsync.value ?? [for (final c in ExpenseCategory.values) c.label];
        final seenCats = <String>{for (final c in storedCats) c.toLowerCase()};
        final allCategories = <String>[...storedCats];
        for (final e in expenses) {
          final label = e.effectiveCategory;
          if (seenCats.add(label.toLowerCase())) {
            allCategories.add(label);
          }
        }

        final categoryTotals =
            ExpenseService.calculateDynamicCategoryTotals(expenses, allCategories);
        final overallTotal = ExpenseService.calculateOverallTotal(expenses);
        final filtered = _selectedCategory == null
            ? expenses
            : expenses
                .where((e) =>
                    e.effectiveCategory.toLowerCase() ==
                    _selectedCategory!.toLowerCase())
                .toList();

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
                  final cols = constraints.maxWidth >= 1000
                      ? 4
                      : constraints.maxWidth >= 600
                          ? 2
                          : 1;
                  final cardWidth =
                      (constraints.maxWidth - (16 * (cols - 1))) / cols;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: cardWidth,
                        child: StatCard(
                          title: 'Overall Expense Total',
                          value: AppFormatters.currency(overallTotal),
                          icon: Icons.account_balance_wallet_rounded,
                          subtitle: '${expenses.length} total records',
                          accentColor: AppTheme.primary,
                        ),
                      ),
                      for (final category in allCategories)
                        Builder(
                          builder: (context) {
                            final matchedEnum = ExpenseCategory.values
                                .where((c) =>
                                    c.label.toLowerCase() ==
                                    category.toLowerCase())
                                .firstOrNull;
                            final count = expenses
                                .where((e) =>
                                    e.effectiveCategory.toLowerCase() ==
                                    category.toLowerCase())
                                .length;
                            return SizedBox(
                              width: cardWidth,
                              child: StatCard(
                                title: category,
                                value: AppFormatters.currency(
                                  categoryTotals[category] ?? 0.0,
                                ),
                                icon: matchedEnum?.icon ?? Icons.label_rounded,
                                subtitle: '$count entries',
                                accentColor: matchedEnum?.color ??
                                    const Color(0xFF6366F1),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: AppTheme.border),
                  boxShadow: AppTheme.cardShadow,
                ),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilterChip(
                          label: const Text('All Categories'),
                          selected: _selectedCategory == null,
                          onSelected: (_) => setState(() {
                            _selectedCategory = null;
                            _currentPage = 0;
                          }),
                        ),
                        for (final category in allCategories)
                          FilterChip(
                            label: Text(category),
                            selected: _selectedCategory?.toLowerCase() ==
                                category.toLowerCase(),
                            onSelected: (_) => setState(() {
                              _selectedCategory = category;
                              _currentPage = 0;
                            }),
                          ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _openExpenseDialog(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Expense'),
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
                          icon: Icons.receipt_long_rounded,
                          title: expenses.isEmpty
                              ? 'No expenses recorded yet'
                              : 'No expenses in this category',
                          message: expenses.isEmpty
                              ? 'Add your first Software, Food, or Tea expense to track Admin spending.'
                              : 'Select "All Categories" or add a new expense.',
                          action: ElevatedButton.icon(
                            onPressed: () => _openExpenseDialog(),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add Expense'),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: FullWidthTableContainer(
                                minWidth: 880,
                                child: DataTable(
                                      headingRowColor: WidgetStateProperty.all(
                                        AppTheme.surfaceSubtle,
                                      ),
                                      columns: const [
                                        DataColumn(label: Text('DATE')),
                                        DataColumn(label: Text('TITLE')),
                                        DataColumn(label: Text('CATEGORY')),
                                        DataColumn(label: Text('AMOUNT')),
                                        DataColumn(label: Text('NOTES')),
                                        DataColumn(label: Text('ACTIONS')),
                                      ],
                                      rows: [
                                        for (final item in pageItems)
                                          DataRow(
                                            cells: [
                                              DataCell(
                                                Text(
                                                  AppFormatters.date(item.date),
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  item.title,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                StatusBadge(
                                                  label: item.effectiveCategory,
                                                  color: item.effectiveColor,
                                                ),
                                              ),
                                              DataCell(
                                                Text(
                                                  AppFormatters.currency(
                                                    item.amount,
                                                  ),
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontFeatures: [
                                                      FontFeature
                                                          .tabularFigures(),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                ConstrainedBox(
                                                  constraints:
                                                      const BoxConstraints(
                                                    maxWidth: 240,
                                                  ),
                                                  child: Text(
                                                    (item.notes ?? '').isEmpty
                                                        ? '—'
                                                        : item.notes!,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ),
                                              DataCell(
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    IconButton(
                                                      tooltip: 'Edit Expense',
                                                      onPressed: () =>
                                                          _openExpenseDialog(
                                                        existing: item,
                                                      ),
                                                      icon: const Icon(
                                                        Icons.edit_outlined,
                                                        size: 19,
                                                      ),
                                                    ),
                                                    IconButton(
                                                      tooltip: 'Delete Expense',
                                                      onPressed: () =>
                                                          _deleteExpense(item),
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

class _ExpenseFormDialog extends ConsumerStatefulWidget {
  const _ExpenseFormDialog({
    required this.currentAdmin,
    this.existing,
    required this.onSaved,
  });

  final AppUser currentAdmin;
  final ExpenseRecord? existing;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_ExpenseFormDialog> createState() => _ExpenseFormDialogState();
}

class _ExpenseFormDialogState extends ConsumerState<_ExpenseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;
  late String _categoryLabel;
  late DateTime _selectedDate;
  bool _submitting = false;
  String? _inlineError;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _titleController = TextEditingController(text: e?.title ?? '');
    _amountController = TextEditingController(
      text: e != null ? e.amount.toStringAsFixed(2) : '',
    );
    _notesController = TextEditingController(text: e?.notes ?? '');
    _categoryLabel = e?.effectiveCategory ?? ExpenseCategory.software.label;
    _selectedDate = e?.date ?? DateTime.now();
  }

  Future<void> _openAddCategoryDialog() async {
    final newCat = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AddCategoryDialog(),
    );
    if (newCat != null && mounted) {
      setState(() => _categoryLabel = newCat);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;

    setState(() {
      _submitting = true;
      _inlineError = null;
    });

    try {
      final service = ref.read(expenseServiceProvider);
      final enumCat = ExpenseCategory.fromLabel(_categoryLabel);
      if (_isEdit) {
        await service.updateExpense(
          id: widget.existing!.id,
          title: _titleController.text,
          category: enumCat,
          categoryLabel: _categoryLabel,
          amount: amount,
          date: _selectedDate,
          notes: _notesController.text,
        );
      } else {
        await service.addExpense(
          title: _titleController.text,
          category: enumCat,
          categoryLabel: _categoryLabel,
          amount: amount,
          date: _selectedDate,
          createdByUid: widget.currentAdmin.uid,
          createdByName: widget.currentAdmin.name,
          notes: _notesController.text,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on ExpenseServiceException catch (e) {
      if (mounted) setState(() => _inlineError = e.message);
    } catch (e) {
      if (mounted) setState(() => _inlineError = 'Failed to save expense: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Expense' : 'Add Expense'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_inlineError != null) ...[
                Text(
                  _inlineError!,
                  style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
                const SizedBox(height: 10),
              ],
              TextFormField(
                controller: _titleController,
                decoration: const InputDecoration(labelText: 'Expense Title'),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Title is required'
                    : null,
              ),
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final cats = ref.watch(expenseCategoriesStreamProvider).value ??
                      [for (final c in ExpenseCategory.values) c.label];
                  final dropdownItems = <String>[
                    ...cats,
                    if (!cats.any(
                        (c) => c.toLowerCase() == _categoryLabel.toLowerCase()))
                      _categoryLabel,
                  ];
                  final currentValue = dropdownItems.firstWhere(
                    (c) => c.toLowerCase() == _categoryLabel.toLowerCase(),
                    orElse: () => dropdownItems.first,
                  );
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('exp_cat_${dropdownItems.join("|")}_$currentValue'),
                          isExpanded: true,
                          initialValue: currentValue,
                          decoration:
                              const InputDecoration(labelText: 'Category'),
                          items: [
                            for (final cat in dropdownItems)
                              DropdownMenuItem(
                                value: cat,
                                child: Text(cat, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (cat) {
                            if (cat != null) {
                              setState(() => _categoryLabel = cat);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: IconButton.filledTonal(
                          tooltip: 'Add New Category',
                          onPressed: _submitting ? null : _openAddCategoryDialog,
                          icon: const Icon(Icons.add_rounded, size: 20),
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Amount (INR)',
                  prefixText: '₹ ',
                ),
                validator: (v) {
                  final parsed = double.tryParse(v?.trim() ?? '');
                  if (parsed == null || parsed <= 0) {
                    return 'Enter a valid amount greater than 0';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Expense Date',
                    suffixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  child: Text(AppFormatters.date(_selectedDate)),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (Optional)',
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
          child: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(_isEdit ? 'Save Changes' : 'Save Expense'),
        ),
      ],
    );
  }
}

class _AddCategoryDialog extends ConsumerStatefulWidget {
  const _AddCategoryDialog();

  @override
  ConsumerState<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends ConsumerState<_AddCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final created = await ref
          .read(expenseServiceProvider)
          .addCategory(_nameCtrl.text);
      if (mounted) Navigator.of(context).pop(created);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Expense Category'),
      content: SizedBox(
        width: 360,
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
                const SizedBox(height: 8),
              ],
              TextFormField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Category Name *',
                  hintText: 'e.g. Travel, Marketing, Internet',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Adding...' : 'Add Category'),
        ),
      ],
    );
  }
}
