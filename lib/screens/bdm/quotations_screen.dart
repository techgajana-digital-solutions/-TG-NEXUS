import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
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
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';
import 'package:tg_nexus/widgets/tg_logo.dart';

class QuotationsScreen extends ConsumerStatefulWidget {
  const QuotationsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<QuotationsScreen> createState() => _QuotationsScreenState();
}

class _QuotationsScreenState extends ConsumerState<QuotationsScreen>
    with WidgetsBindingObserver {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
  QuotationStatus? _statusFilter;
  int _currentPage = 0;
  QuotationRecord? _pendingWhatsAppQuotation;
  bool _askingSendConfirmation = false;

  bool get _isAdmin => widget.currentUser.role == UserRole.admin;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _pendingWhatsAppQuotation != null &&
        !_askingSendConfirmation) {
      final pending = _pendingWhatsAppQuotation!;
      Future<void>.delayed(const Duration(milliseconds: 250), () {
        if (mounted) {
          _promptWhatsAppSendResult(pending);
        }
      });
    }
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

  Future<void> _openForm({QuotationRecord? existing}) async {
    final isEditResult = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          backgroundColor: AppTheme.background,
          body: SafeArea(
            child: _QuotationBuilderView(
              currentUser: widget.currentUser,
              existing: existing,
              onCancel: () => Navigator.of(ctx).pop(),
              onSaved: (isEdit) => Navigator.of(ctx).pop(isEdit),
            ),
          ),
        ),
      ),
    );
    if (isEditResult != null && mounted) {
      _toast(
        isEditResult
            ? 'Quotation updated & sent to Admin.'
            : 'Quotation sent to Admin for approval.',
      );
    }
  }

  Future<void> _reviewQuotation(QuotationRecord quo, bool accept) async {
    final actionLabel = accept ? 'Accept' : 'Reject';
    final confirmed = await showConfirmDialog(
      context: context,
      title: '$actionLabel Quotation',
      message:
          '$actionLabel quotation ${quo.quotationNumber} for ${quo.customerName} (${AppFormatters.currency(quo.total)})?',
      confirmLabel: actionLabel,
      isDestructive: !accept,
    );
    if (!confirmed) return;

    try {
      await ref.read(bdmServiceProvider).reviewQuotation(
            quotation: quo,
            accepted: accept,
            admin: widget.currentUser,
          );
      _toast(
        accept
            ? 'Quotation ${quo.quotationNumber} accepted.'
            : 'Quotation ${quo.quotationNumber} rejected.',
      );
    } catch (e) {
      _toast('Failed to update quotation: $e', isError: true);
    }
  }

  Future<void> _downloadQuotationPdf(QuotationRecord quo) async {
    try {
      final bytes = await PdfService.buildQuotationPdfBytes(quo);
      final safeName =
          quo.quotationNumber.replaceAll(RegExp(r'[/\\:*?"<>|]'), '-');
      final savedPath = await downloadPdfPlatform(
        pdfBytes: bytes,
        safeName: safeName,
      );
      _toast('PDF downloaded to $savedPath');
    } catch (e) {
      _toast('Failed to download PDF: $e', isError: true);
    }
  }

  Future<void> _sendToClient(QuotationRecord quo) async {
    try {
      final bytes = await PdfService.buildQuotationPdfBytes(quo);
      final safeName =
          quo.quotationNumber.replaceAll(RegExp(r'[/\\:*?"<>|]'), '-');
      final digits = quo.customerPhone.replaceAll(RegExp(r'[^0-9]'), '');
      final phone = digits.length == 10 ? '91$digits' : digits;

      _pendingWhatsAppQuotation = quo;

      final savedPath = await sendQuotationOnWhatsAppPlatform(
        pdfBytes: bytes,
        safeName: safeName,
        phone: phone,
      );

      _toast(
        'PDF downloaded ($savedPath) & copied! Press Ctrl+V in WhatsApp to send.',
      );
    } catch (e) {
      _pendingWhatsAppQuotation = null;
      _toast('Failed to open WhatsApp: $e', isError: true);
    }
  }

  Future<void> _requestCorrections(QuotationRecord quo) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _CorrectionNoteDialog(
        quotationNumber: quo.quotationNumber,
        customerName: quo.customerName,
      ),
    );
    if (note == null || note.isEmpty) return;

    try {
      await ref.read(bdmServiceProvider).requestQuotationCorrections(
            quotation: quo,
            correctionNote: note,
            admin: widget.currentUser,
          );
      _toast('Corrections sent to BDM for ${quo.quotationNumber}.');
    } catch (e) {
      _toast('Failed to send corrections: $e', isError: true);
    }
  }

  Future<void> _completeCorrections(QuotationRecord quo) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Completed the Corrections',
      message:
          'Submit ${quo.quotationNumber} back to Admin for approval?',
      confirmLabel: 'Submit to Admin',
    );
    if (!confirmed) return;

    try {
      await ref.read(bdmServiceProvider).completeQuotationCorrections(
            quotation: quo,
            bdm: widget.currentUser,
          );
      _toast('Corrections submitted to Admin for ${quo.quotationNumber}.');
    } catch (e) {
      _toast('Failed to submit corrections: $e', isError: true);
    }
  }

  Future<void> _promptWhatsAppSendResult(QuotationRecord quo) async {
    if (!mounted || _askingSendConfirmation) return;
    _askingSendConfirmation = true;
    _pendingWhatsAppQuotation = null;
    try {
      final sent = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Quotation Sent Status'),
          content: Text(
            'Did you send quotation ${quo.quotationNumber} to ${quo.customerName} on WhatsApp?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('No, Not Sent'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Yes, Sent'),
            ),
          ],
        ),
      );
      if (sent == true && mounted) {
        await ref.read(bdmServiceProvider).markQuotationSentToClient(
              quotation: quo,
              bdm: widget.currentUser,
            );
        _toast('Quotation ${quo.quotationNumber} marked as sent to client.');
      } else if (sent == false && mounted) {
        _toast('Quotation ${quo.quotationNumber} not marked as sent.');
      }
    } catch (e) {
      if (mounted) {
        _toast('Failed to update sent status: $e', isError: true);
      }
    } finally {
      _askingSendConfirmation = false;
    }
  }

  Future<void> _viewQuotation(QuotationRecord quo) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 760,
          height: MediaQuery.sizeOf(ctx).height * 0.86,
          child: Column(
            children: [
              if (quo.correctionNote.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  color: const Color(0xFFFFF7ED),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.edit_note_rounded,
                        color: Color(0xFFEA580C),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              quo.correctionByName.isNotEmpty
                                  ? 'Admin Corrections (${quo.correctionByName})'
                                  : 'Admin Corrections',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: Color(0xFF9A3412),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              quo.correctionNote,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF7C2D12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: Container(
                  color: const Color(0xFFEEF2F7),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 740),
                        child: _QuotationDocumentPreview(quo: quo),
                      ),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_isAdmin ||
                        quo.status == QuotationStatus.accepted ||
                        quo.status == QuotationStatus.sentToClient) ...[
                      OutlinedButton.icon(
                        onPressed: () => PdfService.previewQuotation(quo),
                        icon: const Icon(Icons.download_rounded, size: 17),
                        label: const Text('Download / Print PDF'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (_isAdmin &&
                        quo.status == QuotationStatus.pendingAdmin) ...[
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFEA580C),
                          side: const BorderSide(color: Color(0xFFEA580C)),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _requestCorrections(quo);
                        },
                        icon: const Icon(Icons.edit_note_rounded, size: 17),
                        label: const Text('Add Corrections'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.danger,
                          side: const BorderSide(color: AppTheme.danger),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _reviewQuotation(quo, false);
                        },
                        child: const Text('Reject'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _reviewQuotation(quo, true);
                        },
                        child: const Text('Approve'),
                      ),
                      const SizedBox(width: 8),
                    ] else if (!_isAdmin &&
                        quo.status == QuotationStatus.correctionNeeded) ...[
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _openForm(existing: quo);
                        },
                        icon: const Icon(Icons.edit_outlined, size: 17),
                        label: const Text('Edit Quotation'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.success,
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _completeCorrections(quo);
                        },
                        icon: const Icon(Icons.task_alt_rounded, size: 17),
                        label: const Text('Completed the Corrections'),
                      ),
                      const SizedBox(width: 8),
                    ] else if (!_isAdmin &&
                        quo.status == QuotationStatus.accepted) ...[
                      ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          _sendToClient(quo);
                        },
                        icon: const Icon(Icons.send_rounded, size: 17),
                        label: const Text('Send to Client'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteQuotation(QuotationRecord quo) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Quotation',
      message: 'Permanently delete quotation ${quo.quotationNumber}?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(bdmServiceProvider).deleteQuotation(quo.id);
      _toast('Quotation ${quo.quotationNumber} deleted.');
    } catch (e) {
      _toast('Failed to delete quotation: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quotationsAsync = ref.watch(quotationsStreamProvider);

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
                      hintText: 'Search quotation #, customer...',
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
                  width: 210,
                  child: DropdownButtonFormField<QuotationStatus?>(
                    isExpanded: true,
                    initialValue: _statusFilter,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: [
                      const DropdownMenuItem<QuotationStatus?>(
                        value: null,
                        child: Text(
                          'All Statuses',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const DropdownMenuItem<QuotationStatus?>(
                        value: QuotationStatus.accepted,
                        child: Text(
                          'Approved',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const DropdownMenuItem<QuotationStatus?>(
                        value: QuotationStatus.rejected,
                        child: Text(
                          'Rejected',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const DropdownMenuItem<QuotationStatus?>(
                        value: QuotationStatus.correctionNeeded,
                        child: Text(
                          'Corrections Needed',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const DropdownMenuItem<QuotationStatus?>(
                        value: QuotationStatus.sentToClient,
                        child: Text(
                          'Successful to Client',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() {
                      _statusFilter = v;
                      _currentPage = 0;
                    }),
                  ),
                ),
                if (!_isAdmin)
                  ElevatedButton.icon(
                    onPressed: () => _openForm(),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New Quotation'),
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
              child: quotationsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load quotations',
                  message: '$err',
                ),
                data: (quotations) {
                  final filtered = quotations.where((q) {
                    final s = _search.trim().toLowerCase();
                    final matchesSearch = s.isEmpty ||
                        q.quotationNumber.toLowerCase().contains(s) ||
                        q.customerName.toLowerCase().contains(s);
                    final matchesStatus = _statusFilter == null ||
                        (_statusFilter == QuotationStatus.sentToClient
                            ? q.isSentToClient
                            : _statusFilter == QuotationStatus.accepted
                                ? (q.status == QuotationStatus.accepted &&
                                    !q.isSentToClient)
                                : q.status == _statusFilter);
                    return matchesSearch && matchesStatus;
                  }).toList();

                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: Icons.request_quote_rounded,
                      title: 'No quotations found',
                      message: 'Create your first quotation to generate PDFs.',
                      action: ElevatedButton.icon(
                        onPressed: () => _openForm(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New Quotation'),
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
                                  DataColumn(label: Text('QUOTATION #')),
                                  DataColumn(label: Text('CUSTOMER')),
                                  DataColumn(label: Text('ISSUE DATE')),
                                  DataColumn(label: Text('VALID UNTIL')),
                                  DataColumn(label: Text('TOTAL')),
                                  DataColumn(label: Text('STATUS')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final quo in pageItems)
                                    DataRow(
                                      key: ValueKey(quo.id),
                                      cells: [
                                        DataCell(
                                          InkWell(
                                            onTap: () => _viewQuotation(quo),
                                            child: Text(
                                              quo.quotationNumber,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.primary,
                                              ),
                                            ),
                                          ),
                                        ),
                                        DataCell(Text(quo.customerName)),
                                        DataCell(
                                          Text(
                                            AppFormatters.date(quo.issueDate),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            AppFormatters.date(quo.validUntil),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            AppFormatters.currency(quo.total),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          StatusBadge(
                                            label: quo.isSentToClient
                                                ? 'Successful to Client'
                                                : quo.status.label,
                                            color: quo.isSentToClient
                                                ? const Color(0xFF2563EB)
                                                : quo.status.color,
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            key: ValueKey('${quo.id}_actions'),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                key: ValueKey('${quo.id}_view'),
                                                tooltip: 'View Quotation',
                                                onPressed: () =>
                                                    _viewQuotation(quo),
                                                icon: const Icon(
                                                  Icons.visibility_outlined,
                                                  size: 19,
                                                ),
                                              ),
                                              if (_isAdmin ||
                                                  quo.status ==
                                                      QuotationStatus
                                                          .accepted ||
                                                  quo.status ==
                                                      QuotationStatus
                                                          .sentToClient)
                                                IconButton(
                                                  key: ValueKey(
                                                    '${quo.id}_download',
                                                  ),
                                                  tooltip: 'Download PDF',
                                                  onPressed: () =>
                                                      _downloadQuotationPdf(quo),
                                                  icon: const Icon(
                                                    Icons.download_rounded,
                                                    size: 19,
                                                    color: AppTheme.primary,
                                                  ),
                                                ),
                                              if (!_isAdmin &&
                                                  (quo.status ==
                                                          QuotationStatus
                                                              .accepted ||
                                                      quo.status ==
                                                          QuotationStatus
                                                              .sentToClient))
                                                IconButton(
                                                  key: ValueKey(
                                                    '${quo.id}_whatsapp',
                                                  ),
                                                  tooltip: 'Send on WhatsApp',
                                                  onPressed: () =>
                                                      _sendToClient(quo),
                                                  icon: const Icon(
                                                    Icons.send_rounded,
                                                    size: 20,
                                                    color: AppTheme.success,
                                                  ),
                                                )
                                              else ...[
                                                if (_isAdmin &&
                                                    quo.status ==
                                                        QuotationStatus
                                                            .pendingAdmin) ...[
                                                  IconButton(
                                                    key: ValueKey(
                                                      '${quo.id}_approve',
                                                    ),
                                                    tooltip:
                                                        'Approve Quotation',
                                                    onPressed: () =>
                                                        _reviewQuotation(
                                                      quo,
                                                      true,
                                                    ),
                                                    icon: const Icon(
                                                      Icons
                                                          .check_circle_outline_rounded,
                                                      size: 20,
                                                      color: AppTheme.success,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    key: ValueKey(
                                                      '${quo.id}_reject',
                                                    ),
                                                    tooltip: 'Reject Quotation',
                                                    onPressed: () =>
                                                        _reviewQuotation(
                                                      quo,
                                                      false,
                                                    ),
                                                    icon: const Icon(
                                                      Icons.cancel_outlined,
                                                      size: 20,
                                                      color: AppTheme.danger,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    key: ValueKey(
                                                      '${quo.id}_correct',
                                                    ),
                                                    tooltip: 'Add Corrections',
                                                    onPressed: () =>
                                                        _requestCorrections(
                                                      quo,
                                                    ),
                                                    icon: const Icon(
                                                      Icons.edit_note_rounded,
                                                      size: 20,
                                                      color: Color(0xFFEA580C),
                                                    ),
                                                  ),
                                                ],
                                                if (!_isAdmin &&
                                                    (quo.status ==
                                                            QuotationStatus
                                                                .pendingAdmin ||
                                                        quo.status ==
                                                            QuotationStatus
                                                                .rejected ||
                                                        quo.status ==
                                                            QuotationStatus
                                                                .correctionNeeded))
                                                  IconButton(
                                                    key: ValueKey(
                                                      '${quo.id}_edit',
                                                    ),
                                                    tooltip: 'Edit Quotation',
                                                    onPressed: () =>
                                                        _openForm(
                                                      existing: quo,
                                                    ),
                                                    icon: const Icon(
                                                      Icons.edit_outlined,
                                                      size: 19,
                                                    ),
                                                  ),
                                                if (!_isAdmin &&
                                                    quo.status ==
                                                        QuotationStatus
                                                            .correctionNeeded)
                                                  IconButton(
                                                    key: ValueKey(
                                                      '${quo.id}_done_corr',
                                                    ),
                                                    tooltip:
                                                        'Completed the Corrections',
                                                    onPressed: () =>
                                                        _completeCorrections(
                                                      quo,
                                                    ),
                                                    icon: const Icon(
                                                      Icons.task_alt_rounded,
                                                      size: 20,
                                                      color: AppTheme.success,
                                                    ),
                                                  ),
                                              ],
                                              if (!_isAdmin)
                                                IconButton(
                                                  key: ValueKey(
                                                    '${quo.id}_delete',
                                                  ),
                                                  tooltip: 'Delete Quotation',
                                                  onPressed: () =>
                                                      _deleteQuotation(quo),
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

class _QuotationDocumentPreview extends StatelessWidget {
  const _QuotationDocumentPreview({
    required this.quo,
    this.onReorderSections,
  });

  final QuotationRecord quo;
  final void Function(int oldIndex, int newIndex, List<String> visibleKeys)?
      onReorderSections;

  List<String> _linesOf(String raw) => raw
      .split('\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Widget _metaRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customerName = quo.customerName.trim().isEmpty
        ? 'Client Name'
        : quo.customerName.trim();
    final projectHeading = quo.projectTitle.trim().isNotEmpty
        ? 'QUOTATION – ${quo.projectTitle.trim().toUpperCase()}'
        : 'QUOTATION';
    final subjectText = quo.subject.trim().isNotEmpty
        ? quo.subject.trim()
        : (quo.projectTitle.trim().isNotEmpty
            ? 'Quotation for ${quo.projectTitle.trim()}'
            : 'Commercial Quotation for $customerName');
    final introText = quo.introText.trim().isNotEmpty
        ? quo.introText.trim()
        : 'Thank you for your interest. We are pleased to submit our quotation for ${quo.projectTitle.trim().isNotEmpty ? quo.projectTitle.trim() : 'your requirements'} for $customerName.';
    final scopeLines = _linesOf(quo.scopeOfWork);
    final paymentLines = _linesOf(quo.paymentTerms);
    final termsLines = _linesOf(quo.termsAndConditions);
    final cancelLines = _linesOf(quo.cancellationPolicy);

    var secIdx = 1;
    Widget secHeader(String title, {int? dragIndex}) {
      secIdx++;
      final titleText = Text(
        '$secIdx. $title',
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: AppTheme.textPrimary,
        ),
      );
      return Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: dragIndex == null
            ? titleText
            : Row(
                children: [
                  ReorderableDragStartListener(
                    index: dragIndex,
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.drag_indicator_rounded,
                          size: 18,
                          color: AppTheme.primary.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: titleText),
                ],
              ),
      );
    }

    Widget bullet(String text) => Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  ', style: TextStyle(fontSize: 13.5)),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppTheme.textPrimary,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        );

    Widget pageCard(Widget child) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 30),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.border),
            boxShadow: AppTheme.cardShadow,
          ),
          child: child,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        pageCard(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const TgLogo(size: 52, borderRadius: 8),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Center(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'TECHGAJANA PVT. LTD.',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF1E3A8A),
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Thiruvalluvar Street, Near MGR Statue, Villianur, Puducherry – 605110',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          Text(
                            'Email: techgajana@gmail.com • Phone: +91 63826 19604',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 40),
                ],
              ),
        const Divider(height: 24, thickness: 1.2),
        Center(
          child: Text(
            projectHeading,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'To:',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text('$customerName,', style: const TextStyle(fontSize: 13.5)),
                  if (quo.customerAddress.isNotEmpty)
                    Text(
                      quo.customerAddress,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  if (quo.customerPhone.isNotEmpty)
                    Text(
                      'Phone: ${quo.customerPhone}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  if (quo.customerEmail.isNotEmpty)
                    Text(
                      'Email: ${quo.customerEmail}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 24),
            SizedBox(
              width: 250,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _metaRow('Quotation No:', quo.quotationNumber),
                  _metaRow('Date:', AppFormatters.longDate(quo.issueDate)),
                  _metaRow(
                    'Valid Until:',
                    AppFormatters.longDate(quo.validUntil),
                  ),
                  if (quo.projectTitle.trim().isNotEmpty)
                    _metaRow('Project:', quo.projectTitle.trim()),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 13.5, color: AppTheme.textPrimary),
            children: [
              const TextSpan(
                text: 'Subject: ',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: subjectText),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('Dear Sir/Madam,', style: TextStyle(fontSize: 13.5)),
        const SizedBox(height: 4),
        Text(introText, style: const TextStyle(fontSize: 13.5, height: 1.45)),
        const SizedBox(height: 18),
        const Text(
          '1. Commercial Summary',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppTheme.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: AppTheme.textPrimary, width: 1.2),
              bottom: BorderSide(color: AppTheme.textPrimary, width: 1.2),
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppTheme.textPrimary, width: 1),
                  ),
                ),
                child: const Row(
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text(
                        'S.No',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'Description',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 130,
                      child: Text(
                        'Amount (INR)',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < quo.lineItems.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          quo.lineItems[i].description.isEmpty
                              ? 'Service / Item'
                              : (quo.lineItems[i].quantity > 1
                                  ? '${quo.lineItems[i].description} (Qty: ${quo.lineItems[i].quantity.toStringAsFixed(0)})'
                                  : quo.lineItems[i].description),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      SizedBox(
                        width: 130,
                        child: Text(
                          AppFormatters.plainAmount(quo.lineItems[i].amount),
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              if (quo.discount > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 44),
                      const Expanded(
                        child: Text('Discount', style: TextStyle(fontSize: 13)),
                      ),
                      SizedBox(
                        width: 130,
                        child: Text(
                          '- ${AppFormatters.plainAmount(quo.discount)}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppTheme.border)),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 44),
                    const Expanded(
                      child: Text(
                        'Grand Total',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 130,
                      child: Text(
                        AppFormatters.plainAmount(quo.total),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Amount in words: ${AppFormatters.amountInWords(quo.total)}',
          style: const TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic),
        ),
        const Text(
          'GST is not applicable. Techgajana Pvt. Ltd. is not registered under GST.',
          style: TextStyle(fontSize: 12.5, fontStyle: FontStyle.italic),
        ),
        ...() {
          final entries = <MapEntry<String, Widget>>[];
          final visibleKeys = <String>[];

          for (final key in quo.resolvedSectionOrder) {
            if (key.startsWith('custom:')) {
              for (var i = 0; i < quo.customSections.length; i++) {
                final cs = quo.customSections[i];
                final csKey =
                    'custom:${cs.id.isNotEmpty ? cs.id : i}';
                if (key == csKey &&
                    (cs.heading.trim().isNotEmpty || cs.rows.isNotEmpty)) {
                  final dragIdx =
                      onReorderSections != null ? visibleKeys.length : null;
                  visibleKeys.add(key);
                  entries.add(
                    MapEntry(
                      key,
                      Column(
                        key: ValueKey(key),
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          secHeader(
                            cs.heading.trim().isNotEmpty
                                ? cs.heading.trim()
                                : 'Details',
                            dragIndex: dragIdx,
                          ),
                          if (cs.description.trim().isNotEmpty) ...[
                            Text(
                              cs.description.trim(),
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          if (cs.columns.isNotEmpty)
                            Container(
                              decoration: const BoxDecoration(
                                border: Border(
                                  top: BorderSide(
                                    color: AppTheme.textPrimary,
                                    width: 1.2,
                                  ),
                                  bottom: BorderSide(
                                    color: AppTheme.textPrimary,
                                    width: 1.2,
                                  ),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                    decoration: const BoxDecoration(
                                      border: Border(
                                        bottom: BorderSide(
                                          color: AppTheme.textPrimary,
                                          width: 1,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (final col in cs.columns)
                                          Expanded(
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                right: 8,
                                              ),
                                              child: Text(
                                                col,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  for (final row in cs.rows)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 7,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          for (var c = 0;
                                              c < cs.columns.length;
                                              c++)
                                            Expanded(
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  right: 8,
                                                ),
                                                child: Text(
                                                  c < row.length ? row[c] : '',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                }
              }
            } else if (key == 'scope' &&
                (quo.scopeSections.isNotEmpty || scopeLines.isNotEmpty)) {
              final dragIdx =
                  onReorderSections != null ? visibleKeys.length : null;
              visibleKeys.add(key);
              entries.add(
                MapEntry(
                  key,
                  Column(
                    key: ValueKey(key),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      secHeader('Scope of Work', dragIndex: dragIdx),
                      if (quo.scopeSections.isNotEmpty)
                        for (final ss in quo.scopeSections) ...[
                          if (ss.heading.trim().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 10, bottom: 5),
                              child: Text(
                                ss.heading.trim(),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                          for (final pt in ss.points) bullet(pt),
                        ]
                      else
                        for (final line in scopeLines) bullet(line),
                    ],
                  ),
                ),
              );
            } else if (key == 'payment' && paymentLines.isNotEmpty) {
              final dragIdx =
                  onReorderSections != null ? visibleKeys.length : null;
              visibleKeys.add(key);
              entries.add(
                MapEntry(
                  key,
                  Column(
                    key: ValueKey(key),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      secHeader('Payment Terms', dragIndex: dragIdx),
                      for (final line in paymentLines) bullet(line),
                    ],
                  ),
                ),
              );
            } else if (key == 'timeline' && quo.timeline.trim().isNotEmpty) {
              final dragIdx =
                  onReorderSections != null ? visibleKeys.length : null;
              visibleKeys.add(key);
              entries.add(
                MapEntry(
                  key,
                  Column(
                    key: ValueKey(key),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      secHeader('Timeline', dragIndex: dragIdx),
                      Text(
                        quo.timeline.trim(),
                        style: const TextStyle(fontSize: 13.5, height: 1.45),
                      ),
                    ],
                  ),
                ),
              );
            } else if (key == 'terms' && termsLines.isNotEmpty) {
              final dragIdx =
                  onReorderSections != null ? visibleKeys.length : null;
              visibleKeys.add(key);
              entries.add(
                MapEntry(
                  key,
                  Column(
                    key: ValueKey(key),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      secHeader('Terms & Conditions', dragIndex: dragIdx),
                      for (var i = 0; i < termsLines.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(left: 16, bottom: 4),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${i + 1}.  ',
                                style: const TextStyle(fontSize: 13.5),
                              ),
                              Expanded(
                                child: Text(
                                  termsLines[i],
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            } else if (key == 'cancellation' && cancelLines.isNotEmpty) {
              final dragIdx =
                  onReorderSections != null ? visibleKeys.length : null;
              visibleKeys.add(key);
              entries.add(
                MapEntry(
                  key,
                  Column(
                    key: ValueKey(key),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      secHeader('Cancellation Policy', dragIndex: dragIdx),
                      for (final line in cancelLines) bullet(line),
                    ],
                  ),
                ),
              );
            }
          }

          if (onReorderSections == null) {
            return entries.map((e) => e.value).toList();
          }
          return [
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              onReorderItem: (oldIndex, newIndex) =>
                  onReorderSections!(oldIndex, newIndex, visibleKeys),
              children: [
                for (final entry in entries)
                  KeyedSubtree(
                    key: ValueKey('reorder_${entry.key}'),
                    child: entry.value,
                  ),
              ],
            ),
          ];
        }(),
            ],
          ),
        ),
        const SizedBox(height: 18),
        pageCard(
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                    if (quo.notes.trim().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        'Additional Notes: ${quo.notes.trim()}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Text(
                      'We look forward to working with $customerName.',
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: const [
                    SizedBox(height: 40),
                    Text('Yours sincerely,', style: TextStyle(fontSize: 13.5)),
                    SizedBox(height: 28),
                    Text(
                      'Authorised Signatory',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Techgajana Pvt. Ltd.',
                      style: TextStyle(fontSize: 13.5),
                    ),
                    Text(
                      'Murali Karthik • COO • 93600 64374',
                      style: TextStyle(fontSize: 13.5),
                    ),
                    SizedBox(height: 26),
                    Text(
                      'Client Acceptance:',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Name: ___________________',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Signature: ___________________',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Date: ______________',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _QuotationBuilderView extends ConsumerStatefulWidget {
  const _QuotationBuilderView({
    required this.currentUser,
    this.existing,
    required this.onCancel,
    required this.onSaved,
  });

  final AppUser currentUser;
  final QuotationRecord? existing;
  final VoidCallback onCancel;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_QuotationBuilderView> createState() =>
      _QuotationBuilderViewState();
}

class _QuotationBuilderViewState extends ConsumerState<_QuotationBuilderView> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addrCtrl;
  late final TextEditingController _projectCtrl;
  late final TextEditingController _subjectCtrl;
  late final TextEditingController _introCtrl;
  late final TextEditingController _scopeCtrl;
  late final TextEditingController _paymentCtrl;
  late final TextEditingController _timelineCtrl;
  late final TextEditingController _termsCtrl;
  late final TextEditingController _cancelCtrl;
  late final TextEditingController _discountCtrl;
  late final TextEditingController _notesCtrl;

  late List<_QEditableLineItem> _items;
  late List<_QCustomSectionEditor> _customSections;
  late List<_QScopeSectionEditor> _scopeSections;
  late List<String> _sectionOrder;
  late DateTime _issueDate;
  late DateTime _validUntil;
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
    _projectCtrl = TextEditingController(text: e?.projectTitle ?? '');
    final initialClient = (e?.customerName.trim().isNotEmpty ?? false)
        ? e!.customerName.trim()
        : 'Client Name';
    _subjectCtrl = TextEditingController(
      text: (e?.subject.trim().isNotEmpty ?? false)
          ? e!.subject
          : 'Commercial Quotation for $initialClient',
    );
    _introCtrl = TextEditingController(
      text: (e?.introText.trim().isNotEmpty ?? false)
          ? e!.introText
          : 'Thank you for your interest. We are pleased to submit our quotation for your requirements for $initialClient.',
    );
    _scopeCtrl = TextEditingController(text: e?.scopeOfWork ?? '');
    _paymentCtrl = TextEditingController(
      text: e?.paymentTerms ?? QuotationRecord.kDefaultQuotationPaymentTerms,
    );
    _timelineCtrl = TextEditingController(
      text: e?.timeline ?? QuotationRecord.kDefaultQuotationTimeline,
    );
    _termsCtrl = TextEditingController(
      text: e?.termsAndConditions ?? QuotationRecord.kDefaultQuotationTerms,
    );
    _cancelCtrl = TextEditingController(
      text: e?.cancellationPolicy ??
          QuotationRecord.kDefaultQuotationCancellationPolicy,
    );
    _discountCtrl = TextEditingController(
      text: e != null ? e.discount.toStringAsFixed(0) : '0',
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _issueDate = e?.issueDate ?? DateTime.now();
    _validUntil = e?.validUntil ?? DateTime.now().add(const Duration(days: 30));
    _items = e != null && e.lineItems.isNotEmpty
        ? e.lineItems
            .map(
              (i) => _QEditableLineItem(
                description: i.description,
                qty: i.quantity,
                rate: i.rate,
              ),
            )
            .toList()
        : [_QEditableLineItem()];
    _customSections = e != null && e.customSections.isNotEmpty
        ? e.customSections.map(_QCustomSectionEditor.fromModel).toList()
        : <_QCustomSectionEditor>[];
    if (e != null && e.scopeSections.isNotEmpty) {
      _scopeSections =
          e.scopeSections.map(_QScopeSectionEditor.fromModel).toList();
    } else if (e != null && e.scopeOfWork.trim().isNotEmpty) {
      _scopeSections = [
        _QScopeSectionEditor(pointsText: e.scopeOfWork.trim()),
      ];
    } else {
      _scopeSections = [_QScopeSectionEditor()];
    }
    _sectionOrder = e != null
        ? List<String>.from(e.resolvedSectionOrder)
        : List<String>.from(QuotationRecord.kDefaultSectionOrder);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _addrCtrl.dispose();
    _projectCtrl.dispose();
    _subjectCtrl.dispose();
    _introCtrl.dispose();
    _scopeCtrl.dispose();
    _paymentCtrl.dispose();
    _timelineCtrl.dispose();
    _termsCtrl.dispose();
    _cancelCtrl.dispose();
    _discountCtrl.dispose();
    _notesCtrl.dispose();
    for (final i in _items) {
      i.dispose();
    }
    for (final s in _customSections) {
      s.dispose();
    }
    for (final s in _scopeSections) {
      s.dispose();
    }
    super.dispose();
  }

  List<QuotationCustomSection> _buildCustomSections() =>
      _customSections.map((s) => s.toModel()).toList();

  List<QuotationScopeSection> _buildScopeSections() => _scopeSections
      .map((s) => s.toModel())
      .where((s) => s.heading.isNotEmpty || s.points.isNotEmpty)
      .toList();

  void _onReorderSections(
    int oldIndex,
    int newIndex,
    List<String> visibleKeys,
  ) {
    if (oldIndex < 0 ||
        oldIndex >= visibleKeys.length ||
        newIndex < 0 ||
        newIndex >= visibleKeys.length) {
      return;
    }
    final movedKey = visibleKeys[oldIndex];
    final targetKey = visibleKeys[newIndex];
    setState(() {
      final order = List<String>.from(_buildLivePreview().resolvedSectionOrder);
      order.remove(movedKey);
      final targetIdx = order.indexOf(targetKey);
      if (targetIdx == -1) {
        order.add(movedKey);
      } else if (oldIndex < newIndex) {
        order.insert(targetIdx + 1, movedKey);
      } else {
        order.insert(targetIdx, movedKey);
      }
      _sectionOrder = order;
    });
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
      await ref.read(bdmServiceProvider).saveQuotation(
            existingId: widget.existing?.id,
            existingNumber: widget.existing?.quotationNumber,
            customerName: _nameCtrl.text,
            customerEmail: _emailCtrl.text,
            customerPhone: _phoneCtrl.text,
            customerAddress: _addrCtrl.text,
            lineItems: lineItems,
            discount: double.tryParse(_discountCtrl.text) ?? 0,
            status: QuotationStatus.pendingAdmin,
            issueDate: _issueDate,
            validUntil: _validUntil,
            notes: _notesCtrl.text,
            projectTitle: _projectCtrl.text,
            subject: _subjectCtrl.text,
            introText: _introCtrl.text,
            scopeOfWork: _scopeCtrl.text,
            paymentTerms: _paymentCtrl.text,
            timeline: _timelineCtrl.text,
            termsAndConditions: _termsCtrl.text,
            cancellationPolicy: _cancelCtrl.text,
            customSections: _buildCustomSections(),
            scopeSections: _buildScopeSections(),
            sectionOrder: _sectionOrder,
            actor: widget.currentUser,
          );
      if (mounted) {
        widget.onSaved(_isEdit);
      }
    } on BdmServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save quotation: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  QuotationRecord _buildLivePreview() {
    final totals = _totals;
    final lineItems = _items
        .map(
          (i) => BillingLineItem(
            description: i.descCtrl.text.trim(),
            quantity: double.tryParse(i.qtyCtrl.text) ?? 1,
            rate: double.tryParse(i.rateCtrl.text) ?? 0,
          ),
        )
        .toList();
    return QuotationRecord(
      id: widget.existing?.id ?? 'preview',
      quotationNumber: widget.existing?.quotationNumber ??
          'TG/QT/${DateTime.now().year}/NEW',
      customerName: _nameCtrl.text,
      customerEmail: _emailCtrl.text,
      customerPhone: _phoneCtrl.text,
      customerAddress: _addrCtrl.text,
      lineItems: lineItems,
      subtotal: totals.subtotal,
      discount: totals.discount,
      total: totals.total,
      status: QuotationStatus.pendingAdmin,
      issueDate: _issueDate,
      validUntil: _validUntil,
      notes: _notesCtrl.text,
      projectTitle: _projectCtrl.text,
      subject: _subjectCtrl.text,
      introText: _introCtrl.text,
      scopeOfWork: _scopeCtrl.text,
      paymentTerms: _paymentCtrl.text,
      timeline: _timelineCtrl.text,
      termsAndConditions: _termsCtrl.text,
      cancellationPolicy: _cancelCtrl.text,
      customSections: _buildCustomSections(),
      scopeSections: _buildScopeSections(),
      sectionOrder: _sectionOrder,
      createdBy: widget.currentUser.uid,
      createdByName: widget.currentUser.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    final livePreview = _buildLivePreview();

    final editorPane = Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.existing != null &&
                  widget.existing!.correctionNote.isNotEmpty) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFFDBA74)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.edit_note_rounded,
                        color: Color(0xFFEA580C),
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.existing!.correctionByName.isNotEmpty
                                  ? 'Admin Corrections (${widget.existing!.correctionByName})'
                                  : 'Admin Corrections',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: Color(0xFF9A3412),
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.existing!.correctionNote,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF7C2D12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) ...[
                Text(
                  _error!,
                  style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                ),
                const SizedBox(height: 10),
              ],
              const Text(
                'Client & Project Details',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _nameCtrl,
                      onChanged: (_) => setState(() {}),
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
                      onChanged: (_) => setState(() {}),
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Phone *'),
                      validator: (v) {
                        final raw = (v ?? '').trim();
                        if (raw.isEmpty) return 'Required';
                        final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
                        if (digits.length < 10) {
                          return 'Enter valid phone number';
                        }
                        return null;
                      },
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
                      decoration:
                          const InputDecoration(labelText: 'Address / City'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _projectCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Project Title *',
                        hintText: 'e.g. Portfolio Landing Page',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _validUntil,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() => _validUntil = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Valid Until',
                          suffixIcon:
                              Icon(Icons.calendar_today_outlined, size: 17),
                        ),
                        child: Text(AppFormatters.date(_validUntil)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _subjectCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Subject',
                  hintText:
                      'e.g. Quotation for Portfolio Landing Page Showcasing Products and Services',
                ),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _introCtrl,
                onChanged: (_) => setState(() {}),
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Opening Paragraph (Optional)',
                  hintText:
                      'Thank you for your interest. We are pleased to submit our quotation...',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text(
                    '1. Commercial Summary (Line Items)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => _items.add(_QEditableLineItem())),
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
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    width: 150,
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
                        'Grand Total: ${AppFormatters.currency(totals.total)}',
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Additional Table Sections (Optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(
                      () => _customSections.add(_QCustomSectionEditor()),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Add Table Section'),
                  ),
                ],
              ),
              for (var sIdx = 0; sIdx < _customSections.length; sIdx++) ...[
                const SizedBox(height: 12),
                Builder(
                  builder: (context) {
                    final sec = _customSections[sIdx];
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: TextFormField(
                                  controller: sec.headingCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Section Heading',
                                    hintText:
                                        'e.g. Estimated Third-Party Running Costs / Delivery Plan',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Delete Section',
                                onPressed: () {
                                  setState(() {
                                    sec.dispose();
                                    _customSections.removeAt(sIdx);
                                  });
                                },
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: AppTheme.danger,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: sec.descCtrl,
                            onChanged: (_) => setState(() {}),
                            maxLines: 2,
                            decoration: const InputDecoration(
                              labelText: 'Paragraph / Description (Optional)',
                              hintText:
                                  'Optional note shown above this table...',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Text(
                                'Table Columns',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => setState(() => sec.addColumn()),
                                icon: const Icon(Icons.add_rounded, size: 16),
                                label: const Text('Add Column'),
                              ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (var c = 0; c < sec.columnCtrls.length; c++)
                                SizedBox(
                                  width: 155,
                                  child: TextFormField(
                                    controller: sec.columnCtrls[c],
                                    onChanged: (_) => setState(() {}),
                                    decoration: InputDecoration(
                                      labelText: 'Col ${c + 1}',
                                      suffixIcon: sec.columnCtrls.length > 1
                                          ? IconButton(
                                              icon: const Icon(
                                                Icons.close_rounded,
                                                size: 16,
                                              ),
                                              onPressed: () => setState(
                                                () => sec.removeColumn(c),
                                              ),
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              const Text(
                                'Table Rows',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                              const Spacer(),
                              TextButton.icon(
                                onPressed: () => setState(() => sec.addRow()),
                                icon: const Icon(Icons.add_rounded, size: 16),
                                label: const Text('Add Item'),
                              ),
                            ],
                          ),
                          for (var r = 0; r < sec.rowCtrls.length; r++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (var c = 0;
                                      c < sec.columnCtrls.length;
                                      c++) ...[
                                    Expanded(
                                      child: TextFormField(
                                        controller: sec.rowCtrls[r][c],
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(
                                          hintText:
                                              sec.columnCtrls[c].text.isEmpty
                                                  ? 'Col ${c + 1}'
                                                  : sec.columnCtrls[c].text,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  IconButton(
                                    tooltip: 'Remove Row',
                                    onPressed: sec.rowCtrls.length > 1
                                        ? () => setState(() => sec.removeRow(r))
                                        : null,
                                    icon: const Icon(
                                      Icons.remove_circle_outline_rounded,
                                      size: 19,
                                      color: AppTheme.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Scope of Work',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(
                      () => _scopeSections.add(_QScopeSectionEditor()),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: const Text('Add Heading'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _scopeSections.length; i++) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _scopeSections[i].headingCtrl,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Sub-Heading (e.g. 1.1 Registration)',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Delete Heading',
                            onPressed: () {
                              setState(() {
                                _scopeSections[i].dispose();
                                _scopeSections.removeAt(i);
                              });
                            },
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: AppTheme.danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _scopeSections[i].pointsCtrl,
                        onChanged: (_) => setState(() {}),
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Points (one bullet per line)',
                          hintText:
                              'Enter each point on a new line...',
                          alignLabelWithHint: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const Text(
                '3. Payment Terms',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _paymentCtrl,
                onChanged: (_) => setState(() {}),
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'One bullet per line',
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                '4. Timeline',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _timelineCtrl,
                onChanged: (_) => setState(() {}),
                maxLines: 2,
                decoration: const InputDecoration(
                  hintText: 'Estimated delivery timeline',
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                '5. Terms & Conditions',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _termsCtrl,
                onChanged: (_) => setState(() {}),
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'One numbered item per line',
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                '6. Cancellation Policy',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _cancelCtrl,
                onChanged: (_) => setState(() {}),
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'One bullet per line',
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Additional Notes',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _notesCtrl,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Optional extra notes',
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final previewPane = Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2F7),
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(AppTheme.cardRadius),
              ),
              border: Border(bottom: BorderSide(color: AppTheme.border)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.visibility_rounded,
                  size: 17,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Live Quotation Preview',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const Spacer(),
                Text(
                  livePreview.quotationNumber,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: _QuotationDocumentPreview(
                    quo: livePreview,
                    onReorderSections: _onReorderSections,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.cardShadow,
            ),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _submitting ? null : widget.onCancel,
                  icon: const Icon(Icons.arrow_back_rounded, size: 17),
                  label: const Text('Back to Quotations'),
                ),
                const SizedBox(width: 14),
                Text(
                  _isEdit
                      ? 'Edit ${widget.existing!.quotationNumber}'
                      : 'Quotation Builder',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                OutlinedButton.icon(
                  onPressed: () => PdfService.previewQuotation(livePreview),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                  label: const Text('Preview PDF'),
                ),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  onPressed: _submitting ? null : _submit,
                  icon: Icon(
                    widget.existing?.status ==
                            QuotationStatus.correctionNeeded
                        ? Icons.task_alt_rounded
                        : Icons.send_rounded,
                    size: 17,
                  ),
                  label: Text(
                    _submitting
                        ? 'Sending...'
                        : widget.existing?.status ==
                                QuotationStatus.correctionNeeded
                            ? 'Completed the Corrections'
                            : 'Send Quotation',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth >= 1000) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 5, child: editorPane),
                      const SizedBox(width: 16),
                      Expanded(flex: 6, child: previewPane),
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(child: editorPane),
                    const SizedBox(height: 14),
                    Expanded(child: previewPane),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _QEditableLineItem {
  _QEditableLineItem({String description = '', double qty = 1, double rate = 0})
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

class _CorrectionNoteDialog extends StatefulWidget {
  const _CorrectionNoteDialog({
    required this.quotationNumber,
    required this.customerName,
  });

  final String quotationNumber;
  final String customerName;

  @override
  State<_CorrectionNoteDialog> createState() => _CorrectionNoteDialogState();
}

class _CorrectionNoteDialogState extends State<_CorrectionNoteDialog> {
  final _ctrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('Add Corrections – ${widget.quotationNumber}'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Client: ${widget.customerName}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _ctrl,
                maxLines: 4,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Correction Details *',
                  hintText: 'Describe the changes BDM needs to make...',
                  alignLabelWithHint: true,
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Please enter correction details'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.of(context).pop(_ctrl.text.trim());
            }
          },
          icon: const Icon(Icons.edit_note_rounded, size: 18),
          label: const Text('Send Corrections'),
        ),
      ],
    );
  }
}

class _QCustomSectionEditor {
  _QCustomSectionEditor({
    String? id,
    String heading = '',
    String description = '',
    List<String>? columns,
    List<List<String>>? rows,
  })  : id = (id != null && id.isNotEmpty)
            ? id
            : 'sec_${DateTime.now().microsecondsSinceEpoch}',
        headingCtrl = TextEditingController(text: heading),
        descCtrl = TextEditingController(text: description),
        columnCtrls = (columns != null && columns.isNotEmpty
                ? columns
                : ['Service', 'Used for', 'Approximate cost'])
            .map((c) => TextEditingController(text: c))
            .toList(),
        rowCtrls = [] {
    final colCount = columnCtrls.length;
    final sourceRows =
        (rows != null && rows.isNotEmpty) ? rows : [List.filled(colCount, '')];
    for (final r in sourceRows) {
      rowCtrls.add(
        List.generate(
          colCount,
          (i) => TextEditingController(text: i < r.length ? r[i] : ''),
        ),
      );
    }
  }

  factory _QCustomSectionEditor.fromModel(QuotationCustomSection m) {
    return _QCustomSectionEditor(
      id: m.id,
      heading: m.heading,
      description: m.description,
      columns: m.columns,
      rows: m.rows,
    );
  }

  final String id;
  final TextEditingController headingCtrl;
  final TextEditingController descCtrl;
  final List<TextEditingController> columnCtrls;
  final List<List<TextEditingController>> rowCtrls;

  void addColumn() {
    columnCtrls.add(TextEditingController(text: 'Column ${columnCtrls.length + 1}'));
    for (final row in rowCtrls) {
      row.add(TextEditingController());
    }
  }

  void removeColumn(int index) {
    if (columnCtrls.length <= 1) return;
    columnCtrls[index].dispose();
    columnCtrls.removeAt(index);
    for (final row in rowCtrls) {
      row[index].dispose();
      row.removeAt(index);
    }
  }

  void addRow() {
    rowCtrls.add(
      List.generate(columnCtrls.length, (_) => TextEditingController()),
    );
  }

  void removeRow(int index) {
    if (rowCtrls.length <= 1) return;
    for (final c in rowCtrls[index]) {
      c.dispose();
    }
    rowCtrls.removeAt(index);
  }

  QuotationCustomSection toModel() {
    return QuotationCustomSection(
      id: id,
      heading: headingCtrl.text.trim(),
      description: descCtrl.text.trim(),
      columns: columnCtrls.map((c) => c.text.trim()).toList(),
      rows: rowCtrls
          .map((r) => r.map((c) => c.text.trim()).toList())
          .where((r) => r.any((cell) => cell.isNotEmpty))
          .toList(),
    );
  }

  void dispose() {
    headingCtrl.dispose();
    descCtrl.dispose();
    for (final c in columnCtrls) {
      c.dispose();
    }
    for (final row in rowCtrls) {
      for (final c in row) {
        c.dispose();
      }
    }
  }
}

class _QScopeSectionEditor {
  _QScopeSectionEditor({
    String heading = '',
    String pointsText = '',
  })  : headingCtrl = TextEditingController(text: heading),
        pointsCtrl = TextEditingController(text: pointsText);

  factory _QScopeSectionEditor.fromModel(QuotationScopeSection m) {
    return _QScopeSectionEditor(
      heading: m.heading,
      pointsText: m.points.join('\n'),
    );
  }

  final TextEditingController headingCtrl;
  final TextEditingController pointsCtrl;

  QuotationScopeSection toModel() {
    final pts = pointsCtrl.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return QuotationScopeSection(
      heading: headingCtrl.text.trim(),
      points: pts,
    );
  }

  void dispose() {
    headingCtrl.dispose();
    pointsCtrl.dispose();
  }
}
