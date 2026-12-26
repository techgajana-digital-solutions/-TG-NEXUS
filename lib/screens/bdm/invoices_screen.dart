import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/bdm_service.dart';
import 'package:tg_nexus/services/pdf_service.dart';
import 'package:tg_nexus/utils/platform_actions.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';
import 'package:tg_nexus/widgets/tg_logo.dart';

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
  int _currentPage = 0;

  bool get _isAdmin => widget.currentUser.isAdmin;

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
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          backgroundColor: AppTheme.background,
          body: SafeArea(
            child: _InvoiceBuilderView(
              currentUser: widget.currentUser,
              existing: existing,
              onSaved: (isEdit) {
                Navigator.of(ctx).pop(true);
                _toast(
                  isEdit
                      ? 'Invoice updated in Firestore.'
                      : 'Invoice created.',
                );
              },
            ),
          ),
        ),
      ),
    );
    if (saved == true && mounted) setState(() {});
  }

  Future<void> _downloadPdf(InvoiceRecord inv) async {
    try {
      final bytes = await PdfService.buildInvoicePdfBytes(inv);
      final safeName = inv.invoiceNumber.replaceAll(
        RegExp(r'[/\\:*?"<>|]'),
        '-',
      );
      final savedPath = await downloadPdfPlatform(
        pdfBytes: bytes,
        safeName: safeName,
      );
      _toast('PDF downloaded to $savedPath');
    } catch (e) {
      _toast('Failed to download PDF: $e', isError: true);
    }
  }

  Future<void> _viewInvoice(InvoiceRecord inv) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 880,
          height: MediaQuery.of(ctx).size.height * 0.9,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
                child: Row(
                  children: [
                    Text(
                      'Invoice — ${inv.invoiceNumber}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    OutlinedButton.icon(
                      onPressed: () => _downloadPdf(inv),
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('Download PDF'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () => PdfService.previewInvoice(inv),
                      icon: const Icon(Icons.print_outlined, size: 17),
                      label: const Text('Print / Preview'),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: _InvoiceDocumentPreview(invoice: inv),
                  ),
                ),
              ),
            ],
          ),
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
                if (!_isAdmin)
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
                    return q.isEmpty ||
                        i.invoiceNumber.toLowerCase().contains(q) ||
                        i.customerName.toLowerCase().contains(q);
                  }).toList();

                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: Icons.receipt_long_rounded,
                      title: 'No invoices found',
                      message: _isAdmin
                          ? 'Invoices created by BDM will appear here.'
                          : 'Create your first invoice to generate PDFs.',
                      action: _isAdmin
                          ? null
                          : ElevatedButton.icon(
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
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final inv in pageItems)
                                    DataRow(
                                      cells: [
                                        DataCell(
                                          InkWell(
                                            onTap: () => _viewInvoice(inv),
                                            child: Text(
                                              inv.invoiceNumber,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.primary,
                                              ),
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
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                tooltip: 'View Invoice',
                                                onPressed: () =>
                                                    _viewInvoice(inv),
                                                icon: const Icon(
                                                  Icons.visibility_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              IconButton(
                                                tooltip: 'Download PDF',
                                                onPressed: () =>
                                                    _downloadPdf(inv),
                                                icon: const Icon(
                                                  Icons.download_rounded,
                                                  size: 19,
                                                  color: AppTheme.primary,
                                                ),
                                              ),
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
                                              if (!_isAdmin) ...[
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
                                                    Icons
                                                        .delete_outline_rounded,
                                                    size: 19,
                                                    color: AppTheme.danger,
                                                  ),
                                                ),
                                              ],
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

class _InvoiceBuilderView extends ConsumerStatefulWidget {
  const _InvoiceBuilderView({
    required this.currentUser,
    this.existing,
    required this.onSaved,
  });

  final AppUser currentUser;
  final InvoiceRecord? existing;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_InvoiceBuilderView> createState() =>
      _InvoiceBuilderViewState();
}

class _InvoiceBuilderViewState extends ConsumerState<_InvoiceBuilderView> {
  static const String _addNewUnitValue = '__add_new_unit__';
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addrCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _notesCtrl;

  late List<_EditableLineItem> _items;
  late List<_EditablePaymentEntry> _payments;
  final List<String> _sessionUnits = [];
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
                unit: i.unit,
              ),
            )
            .toList()
        : [_EditableLineItem()];
    _payments = e != null && e.payments.isNotEmpty
        ? e.payments
            .map(
              (p) => _EditablePaymentEntry(
                label: p.label,
                date: p.date,
                amount: p.amount,
              ),
            )
            .toList()
        : [];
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
    for (final p in _payments) {
      p.dispose();
    }
    super.dispose();
  }

  List<BillingLineItem> get _mappedItems => _items
      .map(
        (i) => BillingLineItem(
          description: i.descCtrl.text.trim(),
          quantity: double.tryParse(i.qtyCtrl.text) ?? 1,
          rate: double.tryParse(i.rateCtrl.text) ?? 0,
          unit: i.unit,
        ),
      )
      .toList();

  List<InvoicePaymentEntry> get _mappedPayments => _payments
      .map(
        (p) => InvoicePaymentEntry(
          label: p.labelCtrl.text.trim().isEmpty
              ? 'Payment'
              : p.labelCtrl.text.trim(),
          date: p.date,
          amount: double.tryParse(p.amountCtrl.text) ?? 0,
        ),
      )
      .toList();

  BillingTotals get _totals {
    final disc = double.tryParse(_discountCtrl.text) ?? 0;
    return BillingTotals.compute(_mappedItems, disc);
  }

  InvoiceRecord get _previewRecord {
    final totals = _totals;
    final e = widget.existing;
    return InvoiceRecord(
      id: e?.id ?? 'preview',
      invoiceNumber: e?.invoiceNumber ?? 'TG/INV/2026/NEW',
      customerName: _nameCtrl.text.trim().isEmpty
          ? 'Client Name'
          : _nameCtrl.text.trim(),
      customerEmail: _emailCtrl.text.trim(),
      customerPhone: _phoneCtrl.text.trim(),
      customerAddress: _addrCtrl.text.trim(),
      lineItems: _mappedItems,
      subtotal: totals.subtotal,
      discount: totals.discount,
      total: totals.total,
      status: _status,
      issueDate: _issueDate,
      dueDate: _dueDate,
      notes: _notesCtrl.text.trim(),
      payments: _mappedPayments,
      createdBy: e?.createdBy ?? widget.currentUser.uid,
      createdByName: e?.createdByName ?? widget.currentUser.name,
      createdAt: e?.createdAt ?? DateTime.now(),
    );
  }

  Future<void> _pickDate({
    required DateTime initial,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => onPicked(picked));
    }
  }

  Future<void> _downloadPreviewPdf() async {
    try {
      final inv = _previewRecord;
      final bytes = await PdfService.buildInvoicePdfBytes(inv);
      final safeName = inv.invoiceNumber.replaceAll(
        RegExp(r'[/\\:*?"<>|]'),
        '-',
      );
      final path = await downloadPdfPlatform(
        pdfBytes: bytes,
        safeName: safeName,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('PDF downloaded to $path'),
          backgroundColor: AppTheme.success,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to download PDF: $e'),
          backgroundColor: AppTheme.danger,
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final lineItems =
        _mappedItems.where((i) => i.description.isNotEmpty).toList();
    final payments = _mappedPayments.where((p) => p.amount > 0).toList();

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
            payments: payments,
            actor: widget.currentUser,
          );
      if (mounted) {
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

  Widget _sectionCard({required String title, Widget? trailing, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textPrimary,
                ),
              ),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Future<void> _openAddUnitDialog(int itemIndex) async {
    final created = await showDialog<String>(
      context: context,
      builder: (_) => const _AddUnitDialog(),
    );
    if (created != null && created.trim().isNotEmpty && mounted) {
      final clean = created.trim();
      setState(() {
        if (!_sessionUnits.any((u) => u.toLowerCase() == clean.toLowerCase())) {
          _sessionUnits.add(clean);
        }
        _items[itemIndex].unit = clean;
      });
    }
  }

  List<String> _resolvedUnits(List<String> fromFirestore) {
    final seen = <String>{};
    final out = <String>[];
    void addIfNew(String raw) {
      final t = raw.trim();
      if (t.isNotEmpty && seen.add(t.toLowerCase())) {
        out.add(t);
      }
    }

    for (final u in BdmService.defaultInvoiceUnits) {
      addIfNew(u);
    }
    for (final u in fromFirestore) {
      addIfNew(u);
    }
    for (final u in _sessionUnits) {
      addIfNew(u);
    }
    for (final item in _items) {
      addIfNew(item.unit);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final preview = _previewRecord;
    final isWide = MediaQuery.of(context).size.width >= 1024;
    final unitsAsync = ref.watch(invoiceUnitsStreamProvider);
    final unitOptions = _resolvedUnits(
      unitsAsync.value ?? BdmService.defaultInvoiceUnits,
    );

    final editorPane = Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.danger.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
              ),
              const SizedBox(height: 14),
            ],
            _sectionCard(
              title: 'Client Details',
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _nameCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            labelText: 'Customer Name *',
                          ),
                          validator: (v) =>
                              (v == null || v.trim().isEmpty) ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _phoneCtrl,
                          onChanged: (_) => setState(() {}),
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
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _addrCtrl,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(labelText: 'Address'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Invoice Details & Status',
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _pickDate(
                        initial: _issueDate,
                        onPicked: (d) => _issueDate = d,
                      ),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Invoice Date',
                          suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                        ),
                        child: Text(AppFormatters.date(_issueDate)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () => _pickDate(
                        initial: _dueDate,
                        onPicked: (d) => _dueDate = d,
                      ),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Due Date',
                          suffixIcon: Icon(Icons.calendar_today_outlined, size: 16),
                        ),
                        child: Text(AppFormatters.date(_dueDate)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<InvoiceStatus>(
                      isExpanded: true,
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Payment Status',
                      ),
                      items: [
                        for (final s in InvoiceStatus.values)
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
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Line Items',
              trailing: TextButton.icon(
                onPressed: () =>
                    setState(() => _items.add(_EditableLineItem())),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add Item'),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: TextFormField(
                              controller: _items[i].descCtrl,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Description',
                                hintText: 'e.g. Custom Software Development',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _items[i].qtyCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(labelText: 'Qty'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('unit_${i}_${_items[i].unit}'),
                              isExpanded: true,
                              initialValue: unitOptions.firstWhere(
                                (u) =>
                                    u.toLowerCase() ==
                                    _items[i].unit.toLowerCase(),
                                orElse: () => unitOptions.first,
                              ),
                              decoration: const InputDecoration(
                                labelText: 'Unit',
                              ),
                              items: [
                                for (final unit in unitOptions)
                                  DropdownMenuItem<String>(
                                    value: unit,
                                    child: Text(
                                      unit,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                const DropdownMenuItem<String>(
                                  value: _addNewUnitValue,
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.add_rounded,
                                        size: 16,
                                        color: AppTheme.primary,
                                      ),
                                      SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          'Add New',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppTheme.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                if (v == _addNewUnitValue) {
                                  _openAddUnitDialog(i);
                                  return;
                                }
                                setState(() => _items[i].unit = v);
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: _items[i].rateCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Rate (₹)',
                              ),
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
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Payment Summary',
              trailing: TextButton.icon(
                onPressed: () => setState(
                  () => _payments.add(
                    _EditablePaymentEntry(
                      label: _payments.isEmpty ? 'Advance' : 'Final Payment',
                      date: DateTime.now(),
                      amount: 0,
                    ),
                  ),
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add Payment'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_payments.isEmpty)
                    const Text(
                      'No payments recorded yet. Click "Add Payment" to log Advance or Milestone payments.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  for (var i = 0; i < _payments.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: TextFormField(
                              controller: _payments[i].labelCtrl,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Label',
                                hintText: 'Advance / Milestone',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: InkWell(
                              onTap: () => _pickDate(
                                initial: _payments[i].date,
                                onPicked: (d) => _payments[i].date = d,
                              ),
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Date',
                                  suffixIcon: Icon(
                                    Icons.calendar_today_outlined,
                                    size: 14,
                                  ),
                                ),
                                child: Text(
                                  AppFormatters.date(_payments[i].date),
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: _payments[i].amountCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Amount (₹)',
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => setState(() {
                              _payments[i].dispose();
                              _payments.removeAt(i);
                            }),
                            icon: const Icon(
                              Icons.remove_circle_outline,
                              size: 18,
                              color: AppTheme.danger,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Received: ${AppFormatters.currency(preview.totalReceived)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Remaining Balance: ${AppFormatters.currency(preview.remainingBalance)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _sectionCard(
              title: 'Discount & Notes',
              child: Column(
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 180,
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
                            'Subtotal: ${AppFormatters.currency(preview.subtotal)}',
                            style: const TextStyle(fontSize: 13),
                          ),
                          Text(
                            'Invoice Total: ${AppFormatters.currency(preview.total)}',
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
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    final previewPane = Container(
      color: const Color(0xFFF1F5F9),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: _InvoiceDocumentPreview(invoice: preview),
        ),
      ),
    );

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: const BoxDecoration(
            color: AppTheme.surface,
            border: Border(bottom: BorderSide(color: AppTheme.border)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Back to Invoices',
                onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 8),
              Text(
                _isEdit
                    ? 'Edit ${widget.existing!.invoiceNumber}'
                    : 'Create Invoice',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () => PdfService.previewInvoice(preview),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                label: const Text('Preview PDF'),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: _downloadPreviewPdf,
                icon: const Icon(Icons.download_rounded, size: 17),
                label: const Text('Download PDF'),
              ),
              const SizedBox(width: 10),
              ElevatedButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined, size: 17),
                label: Text(_submitting ? 'Saving...' : 'Save Invoice'),
              ),
            ],
          ),
        ),
        Expanded(
          child: isWide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 5, child: editorPane),
                    const VerticalDivider(width: 1, color: AppTheme.border),
                    Expanded(flex: 6, child: previewPane),
                  ],
                )
              : DefaultTabController(
                  length: 2,
                  child: Column(
                    children: [
                      const TabBar(
                        tabs: [
                          Tab(text: 'Edit Details'),
                          Tab(text: 'Live Preview'),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [editorPane, previewPane],
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _InvoiceDocumentPreview extends StatelessWidget {
  const _InvoiceDocumentPreview({required this.invoice});

  final InvoiceRecord invoice;

  static const _ink = Color(0xFF1F2937);
  static const _muted = Color(0xFF6B7280);
  static const _gold = Color(0xFFB48436);
  static const _goldDark = Color(0xFF926829);
  static const _border = Color(0xFFE5E7EB);
  static const _cardBg = Color(0xFFF9FAFB);
  static const _creamBg = Color(0xFFFDFBF7);
  static const _creamHighlight = Color(0xFFF7EFE2);

  @override
  Widget build(BuildContext context) {
    final items = invoice.lineItems;
    final phoneText = invoice.customerPhone.trim().isNotEmpty
        ? ' ( ${invoice.customerPhone.trim()} )'
        : '';

    return Container(
      width: 760,
      padding: const EdgeInsets.all(36),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140F172A),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const TgLogo(size: 52, borderRadius: 8),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text(
                        'TechGajana Private Limited',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Thiruvalluvar street, Near MGR statue, Villianur, Puducherry - 605110',
                        style: TextStyle(fontSize: 10.5, color: _muted),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'CIN: U62099PY2026PT009675',
                        style: TextStyle(fontSize: 10.5, color: _muted),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Contact : 9486361101',
                        style: TextStyle(fontSize: 10.5, color: _muted),
                      ),
                    ],
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(
                    'INVOICE',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: _ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '#${invoice.invoiceNumber}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(color: _border, height: 1),
          const SizedBox(height: 16),

          // Invoice Date & Payment Status Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _cardBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'INVOICE DATE',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      AppFormatters.date(invoice.issueDate),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'PAYMENT STATUS',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: _muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      invoice.status.label,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // BILL TO
          Row(
            children: [
              Container(width: 3, height: 14, color: _gold),
              const SizedBox(width: 8),
              const Text(
                'BILL TO',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${invoice.customerName}$phoneText',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          if (invoice.customerEmail.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              invoice.customerEmail.trim(),
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ],
          if (invoice.customerAddress.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              invoice.customerAddress.trim(),
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ],
          const SizedBox(height: 18),

          // Line Items Table
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: _border),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: const BoxDecoration(
                    color: _cardBg,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(5),
                    ),
                  ),
                  child: Row(
                    children: const [
                      SizedBox(
                        width: 28,
                        child: Text(
                          '#',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 5,
                        child: Text(
                          'DESCRIPTION',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'QTY',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'RATE',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(
                          'GST',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Text(
                          'AMOUNT',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: _muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: _border),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'No line items added yet.',
                      style: TextStyle(fontSize: 11.5, color: _muted),
                    ),
                  ),
                for (var i = 0; i < items.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${i + 1}',
                            style: const TextStyle(fontSize: 11.5, color: _muted),
                          ),
                        ),
                        Expanded(
                          flex: 5,
                          child: Text(
                            items[i].description.isEmpty
                                ? 'Item description'
                                : items[i].description,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _ink,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            items[i].formattedQty,
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 11.5, color: _ink),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            AppFormatters.currency(items[i].rate),
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontSize: 11.5, color: _ink),
                          ),
                        ),
                        const SizedBox(
                          width: 44,
                          child: Text(
                            '—',
                            textAlign: TextAlign.right,
                            style: TextStyle(fontSize: 11.5, color: _muted),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(
                            AppFormatters.currency(items[i].amount),
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < items.length - 1)
                    const Divider(height: 1, color: _border),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Two-column Summary: Payment Summary (left) & Totals (right)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _creamBg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFEFE6D5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(width: 3, height: 13, color: _gold),
                          const SizedBox(width: 7),
                          const Text(
                            'PAYMENT SUMMARY',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (invoice.payments.isEmpty)
                        const Text(
                          'No payments recorded',
                          style: TextStyle(fontSize: 11, color: _muted),
                        ),
                      for (final p in invoice.payments) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${p.label} (${AppFormatters.date(p.date)})',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: _muted,
                                  ),
                                ),
                              ),
                              Text(
                                AppFormatters.currency(p.amount),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const Divider(color: Color(0xFFE7DBC6), height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Total received',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          Text(
                            AppFormatters.currency(invoice.totalReceived),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: _creamHighlight,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Remaining balance',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: _goldDark,
                              ),
                            ),
                            Text(
                              AppFormatters.currency(invoice.remainingBalance),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: _goldDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    _totalRow(
                      'Line total',
                      AppFormatters.currency(invoice.subtotal),
                    ),
                    const SizedBox(height: 8),
                    _totalRow(
                      'Subtotal',
                      AppFormatters.currency(invoice.subtotal),
                    ),
                    if (invoice.discount > 0) ...[
                      const SizedBox(height: 8),
                      _totalRow(
                        'Discount',
                        '- ${AppFormatters.currency(invoice.discount)}',
                      ),
                    ],
                    const Divider(color: _border, height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'INVOICE TOTAL',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: _ink,
                          ),
                        ),
                        Text(
                          AppFormatters.currency(invoice.total),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          if (invoice.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text(
              'NOTES',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.7,
                color: _muted,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              invoice.notes.trim(),
              style: const TextStyle(fontSize: 11.5, color: _ink),
            ),
          ],

          const SizedBox(height: 24),
          // Terms & Conditions
          Row(
            children: [
              Container(width: 3, height: 14, color: _gold),
              const SizedBox(width: 8),
              const Text(
                'TERMS & CONDITIONS',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: _ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final t in const [
                      'Payment shall be made according to the payment schedule mentioned in this invoice.',
                      'The remaining balance is payable as agreed in the project payment schedule.',
                      'Project delivery timelines depend on the timely receipt of required content, approvals, and payments from the client.',
                      'All payments should be made to the official payment details provided by TechGajana Private Limited.',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          t,
                          style: const TextStyle(
                            fontSize: 10,
                            color: _muted,
                            height: 1.4,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final t in const [
                      'Any advance payment received will be adjusted against the total invoice amount.',
                      'Any additional features, modifications, or services beyond the agreed scope will be charged separately.',
                      'Any applicable taxes will be charged as specified in the invoice.',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          t,
                          style: const TextStyle(
                            fontSize: 10,
                            color: _muted,
                            height: 1.4,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          const Divider(color: _border, height: 1),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerRight,
            child: Column(
              children: const [
                SizedBox(height: 24),
                Text(
                  'Authorized signatory',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'For TechGajana Private Limited',
                  style: TextStyle(fontSize: 10, color: _muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Column(
              children: const [
                Text(
                  'THANK YOU FOR YOUR BUSINESS',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: _goldDark,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'We appreciate the opportunity to work with you.',
                  style: TextStyle(fontSize: 10.5, color: _muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: _muted),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: _ink,
          ),
        ),
      ],
    );
  }
}

class _AddUnitDialog extends ConsumerStatefulWidget {
  const _AddUnitDialog();

  @override
  ConsumerState<_AddUnitDialog> createState() => _AddUnitDialogState();
}

class _AddUnitDialogState extends ConsumerState<_AddUnitDialog> {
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
    final name = _nameCtrl.text.trim();
    try {
      final created = await ref.read(bdmServiceProvider).addInvoiceUnit(name);
      if (mounted) Navigator.of(context).pop(created);
    } catch (_) {
      // Allow immediate session use even if Firestore rules aren't deployed yet
      if (mounted) Navigator.of(context).pop(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add Qty Unit'),
      content: SizedBox(
        width: 360,
        child: Form(
          key: _formKey,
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
              TextFormField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Unit Name *',
                  hintText: 'e.g. Domain, Month, Year, Hosting',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
                onFieldSubmitted: (_) => _saving ? null : _save(),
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
          child: Text(_saving ? 'Adding...' : 'Add Unit'),
        ),
      ],
    );
  }
}

class _EditableLineItem {
  _EditableLineItem({
    String description = '',
    double qty = 1,
    double rate = 0,
    this.unit = 'Project',
  })  : descCtrl = TextEditingController(text: description),
        qtyCtrl = TextEditingController(text: qty.toStringAsFixed(0)),
        rateCtrl = TextEditingController(text: rate.toStringAsFixed(0));

  final TextEditingController descCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController rateCtrl;
  String unit;

  void dispose() {
    descCtrl.dispose();
    qtyCtrl.dispose();
    rateCtrl.dispose();
  }
}

class _EditablePaymentEntry {
  _EditablePaymentEntry({
    required String label,
    required this.date,
    required double amount,
  })  : labelCtrl = TextEditingController(text: label),
        amountCtrl = TextEditingController(text: amount.toStringAsFixed(0));

  final TextEditingController labelCtrl;
  final TextEditingController amountCtrl;
  DateTime date;

  void dispose() {
    labelCtrl.dispose();
    amountCtrl.dispose();
  }
}
