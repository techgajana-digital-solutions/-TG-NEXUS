import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/bdm_service.dart';
import 'package:tg_nexus/services/pdf_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
  InvoiceStatus? _statusFilter;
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

  Future<void> _openForm({InvoiceRecord? existing}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _InvoiceFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Invoice updated in Firestore.' : 'Invoice created.',
        ),
      ),
    );
  }

  Future<void> _deleteInvoice(InvoiceRecord inv) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Invoice',
      message: 'Permanently delete invoice ${inv.invoiceNumber}?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(bdmServiceProvider).deleteInvoice(inv.id);
      _toast('Invoice ${inv.invoiceNumber} deleted.');
    } catch (e) {
      _toast('Failed to delete invoice: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoicesAsync = ref.watch(invoicesStreamProvider);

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
                      hintText: 'Search invoice #, customer...',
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
                  child: DropdownButtonFormField<InvoiceStatus?>(
                    isExpanded: true,
                    initialValue: _statusFilter,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: [
                      const DropdownMenuItem<InvoiceStatus?>(
                        value: null,
                        child: Text(
                          'All Statuses',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final s in InvoiceStatus.values)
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
                  onPressed: () => _openForm(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New Invoice'),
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
              child: invoicesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load invoices',
                  message: '$err',
                ),
                data: (invoices) {
                  final filtered = invoices.where((i) {
                    final q = _search.trim().toLowerCase();
                    final matchesSearch = q.isEmpty ||
                        i.invoiceNumber.toLowerCase().contains(q) ||
                        i.customerName.toLowerCase().contains(q);
                    final matchesStatus =
                        _statusFilter == null || i.status == _statusFilter;
                    return matchesSearch && matchesStatus;
                  }).toList();

                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: Icons.receipt_long_rounded,
                      title: 'No invoices found',
                      message: 'Create your first invoice to generate PDFs.',
                      action: ElevatedButton.icon(
                        onPressed: () => _openForm(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New Invoice'),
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
                                  DataColumn(label: Text('INVOICE #')),
                                  DataColumn(label: Text('CUSTOMER')),
                                  DataColumn(label: Text('ISSUE DATE')),
                                  DataColumn(label: Text('DUE DATE')),
                                  DataColumn(label: Text('TOTAL')),
                                  DataColumn(label: Text('STATUS')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final inv in pageItems)
                                    DataRow(
                                      cells: [
                                        DataCell(
                                          Text(
                                            inv.invoiceNumber,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.primary,
                                            ),
                                          ),
                                        ),
                                        DataCell(Text(inv.customerName)),
                                        DataCell(
                                          Text(
                                            AppFormatters.date(inv.issueDate),
                                          ),
                                        ),
                                        DataCell(
                                          Text(AppFormatters.date(inv.dueDate)),
                                        ),
                                        DataCell(
                                          Text(
                                            AppFormatters.currency(inv.total),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          StatusBadge(
                                            label: inv.status.label,
                                            color: inv.status.color,
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                tooltip: 'Generate / Print PDF',
                                                onPressed: () =>
                                                    PdfService.previewInvoice(
                                                  inv,
                                                ),
                                                icon: const Icon(
                                                  Icons.picture_as_pdf_outlined,
                                                  size: 19,
                                                  color: AppTheme.primary,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Edit Invoice',
                                                onPressed: () =>
                                                    _openForm(existing: inv),
                                                icon: const Icon(
                                                  Icons.edit_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete Invoice',
                                                onPressed: () =>
                                                    _deleteInvoice(inv),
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

class _InvoiceFormDialog extends ConsumerStatefulWidget {
  const _InvoiceFormDialog({
    required this.currentUser,
    this.existing,
    required this.onSaved,
  });

  final AppUser currentUser;
  final InvoiceRecord? existing;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_InvoiceFormDialog> createState() => _InvoiceFormDialogState();
}

class _InvoiceFormDialogState extends ConsumerState<_InvoiceFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addrCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _notesCtrl;

  late List<_EditableLineItem> _items;
  late InvoiceStatus _status;
  late DateTime _issueDate;
  late DateTime _dueDate;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.customerName ?? '');
    _emailCtrl = TextEditingController(text: e?.customerEmail ?? '');
    _phoneCtrl = TextEditingController(text: e?.customerPhone ?? '');
    _addrCtrl = TextEditingController(text: e?.customerAddress ?? '');
    _discountCtrl = TextEditingController(
      text: e != null ? e.discount.toStringAsFixed(0) : '0',
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _status = e?.status ?? InvoiceStatus.draft;
    _issueDate = e?.issueDate ?? DateTime.now();
    _dueDate = e?.dueDate ?? DateTime.now().add(const Duration(days: 14));
    _items = e != null && e.lineItems.isNotEmpty
        ? e.lineItems
            .map(
              (i) => _EditableLineItem(
                description: i.description,
                qty: i.quantity,
                rate: i.rate,
              ),
            )
            .toList()
        : [_EditableLineItem()];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _addrCtrl.dispose();
    _discountCtrl.dispose();
    _notesCtrl.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  BillingTotals get _totals {
    final mapped = _items
        .map(
          (i) => BillingLineItem(
            description: i.descCtrl.text,
            quantity: double.tryParse(i.qtyCtrl.text) ?? 0,
            rate: double.tryParse(i.rateCtrl.text) ?? 0,
          ),
        )
        .toList();
    final disc = double.tryParse(_discountCtrl.text) ?? 0;
    return BillingTotals.compute(mapped, disc);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final lineItems = _items
        .map(
          (i) => BillingLineItem(
            description: i.descCtrl.text.trim(),
            quantity: double.tryParse(i.qtyCtrl.text) ?? 1,
            rate: double.tryParse(i.rateCtrl.text) ?? 0,
          ),
        )
        .where((i) => i.description.isNotEmpty)
        .toList();

    try {
      await ref.read(bdmServiceProvider).saveInvoice(
            existingId: widget.existing?.id,
            existingNumber: widget.existing?.invoiceNumber,
            customerName: _nameCtrl.text,
            customerEmail: _emailCtrl.text,
            customerPhone: _phoneCtrl.text,
            customerAddress: _addrCtrl.text,
            lineItems: lineItems,
            discount: double.tryParse(_discountCtrl.text) ?? 0,
            status: _status,
            issueDate: _issueDate,
            dueDate: _dueDate,
            notes: _notesCtrl.text,
            actor: widget.currentUser,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on BdmServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save invoice: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    return AlertDialog(
      title: Text(
        _isEdit
            ? 'Edit ${widget.existing!.invoiceNumber}'
            : 'Create Invoice',
      ),
      content: SizedBox(
        width: 640,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _nameCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Customer Name *'),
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
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _emailCtrl,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<InvoiceStatus>(
                        isExpanded: true,
                        initialValue: _status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: [
                          for (final s in InvoiceStatus.values)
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
                const SizedBox(height: 10),
                TextFormField(
                  controller: _addrCtrl,
                  decoration: const InputDecoration(labelText: 'Address'),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Text(
                      'Line Items',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _items.add(_EditableLineItem())),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Add Item'),
                    ),
                  ],
                ),
                for (var i = 0; i < _items.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: TextFormField(
                            controller: _items[i].descCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              hintText: 'Item description',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: TextFormField(
                            controller: _items[i].qtyCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(labelText: 'Qty'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextFormField(
                            controller: _items[i].rateCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration:
                                const InputDecoration(labelText: 'Rate (₹)'),
                          ),
                        ),
                        IconButton(
                          onPressed: _items.length > 1
                              ? () => setState(() {
                                    _items[i].dispose();
                                    _items.removeAt(i);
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
                Row(
                  children: [
                    SizedBox(
                      width: 160,
                      child: TextFormField(
                        controller: _discountCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Discount (₹)',
                        ),
                      ),
                    ),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Subtotal: ${AppFormatters.currency(totals.subtotal)}',
                          style: const TextStyle(fontSize: 13),
                        ),
                        Text(
                          'Total: ${AppFormatters.currency(totals.total)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(labelText: 'Notes'),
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
          child: Text(_submitting ? 'Saving...' : 'Save Invoice'),
        ),
      ],
    );
  }
}

class _EditableLineItem {
  _EditableLineItem({String description = '', double qty = 1, double rate = 0})
      : descCtrl = TextEditingController(text: description),
        qtyCtrl = TextEditingController(text: qty.toStringAsFixed(0)),
        rateCtrl = TextEditingController(text: rate.toStringAsFixed(0));

  final TextEditingController descCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController rateCtrl;

  void dispose() {
    descCtrl.dispose();
    qtyCtrl.dispose();
    rateCtrl.dispose();
  }
}
