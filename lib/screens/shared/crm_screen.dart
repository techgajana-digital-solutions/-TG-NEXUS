import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/screens/shared/crm_lead_detail_screen.dart';
import 'package:tg_nexus/services/crm_service.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

enum CrmAccessMode {
  standard,
  adminSalesPersonsReadOnly,
  adminBdmReadOnly,
}

class CrmScreen extends ConsumerStatefulWidget {
  const CrmScreen({
    super.key,
    required this.currentUser,
    this.accessMode = CrmAccessMode.standard,
  });

  final AppUser currentUser;
  final CrmAccessMode accessMode;

  @override
  ConsumerState<CrmScreen> createState() => _CrmScreenState();
}

class _CrmScreenState extends ConsumerState<CrmScreen> {
  static const int _rowsPerPage = 10;

  final _searchCtrl = TextEditingController();
  final _kanbanScrollCtrl = ScrollController();
  final _kanbanViewportKey = GlobalKey();
  Timer? _autoScrollTimer;
  double _autoScrollVelocity = 0;
  String _search = '';
  String? _stageFilterId;
  CrmLeadRating? _ratingFilter;
  String? _salesPersonFilter; // BDM / Admin only
  DateTime? _createdDate; // BDM / Admin only
  bool _onlyMyCreatedLeads = false; // BDM only
  bool _isKanban = true;
  int _currentPage = 0;
  CrmLead? _selectedLead;

  bool get _isReadOnly => widget.accessMode != CrmAccessMode.standard;
  bool get _isBdm =>
      widget.currentUser.role == UserRole.bdm || _isReadOnly;
  bool get _isBdmOrAdmin =>
      widget.currentUser.role == UserRole.bdm ||
      widget.currentUser.role == UserRole.admin;

  bool _canEditLeadDetails(CrmLead lead) {
    if (_isReadOnly) return false;
    if (widget.currentUser.role == UserRole.admin) return true;
    return lead.createdBy == widget.currentUser.uid;
  }

  bool _canDeleteLead(CrmLead lead) {
    if (_isReadOnly) return false;
    if (widget.currentUser.role == UserRole.admin) return true;
    return lead.createdBy == widget.currentUser.uid;
  }

  bool get _isSalesPersonBoard =>
      !_isBdmOrAdmin ||
      widget.accessMode == CrmAccessMode.adminSalesPersonsReadOnly;

  bool _canMoveLeadToStage(CrmLead lead, CrmStage targetStage) {
    if (_isReadOnly) return false;
    if (lead.stageId == targetStage.id) return false;
    if (!_isBdm) {
      if (CrmService.isBdmOnlyStageName(lead.stageName)) return false;
      return true;
    }

    final current = lead.stageName.trim().toLowerCase();
    final target = targetStage.name.trim().toLowerCase();
    final isTargetAdvanced = target == 'advanced' || target == 'advance';
    final isTargetCompleted = target == 'completed';

    if (current == 'won') return isTargetAdvanced;
    if (current == 'advanced' || current == 'advance') {
      return isTargetCompleted;
    }
    return false;
  }

  Future<void> _handleMoveLeadToStage(CrmLead lead, CrmStage target) async {
    if (!_canMoveLeadToStage(lead, target)) {
      _toast(
        'BDM can only move Won leads to Advanced, and Advanced leads to Completed.',
        isError: true,
      );
      return;
    }

    final lowerTarget = target.name.trim().toLowerCase();
    final isAdvancedTarget =
        lowerTarget == 'advanced' || lowerTarget == 'advance';
    final isCompletedTarget = lowerTarget == 'completed';

    double? budgetAmount;
    double? advanceAmount;
    double? balanceAmount;
    String? reason;

    if (isAdvancedTarget) {
      final res = await showBdmPaymentDialog(
        context,
        lead: lead,
        isCompletedStep: false,
      );
      if (res == null || !mounted) return;
      budgetAmount = res.budgetAmount;
      advanceAmount = res.amount;
      reason = res.reason;
    } else if (isCompletedTarget) {
      final res = await showBdmPaymentDialog(
        context,
        lead: lead,
        isCompletedStep: true,
      );
      if (res == null || !mounted) return;
      balanceAmount = res.amount;
      reason = res.reason;
    } else {
      reason = await showStageReasonDialog(
        context,
        lead: lead,
        targetStage: target,
      );
      if (reason == null || !mounted) return;
    }

    try {
      await ref.read(crmServiceProvider).moveLeadStage(
            lead: lead,
            targetStage: target,
            actor: widget.currentUser,
            budgetAmount: budgetAmount,
            advanceAmount: advanceAmount,
            balanceAmount: balanceAmount,
            reason: reason,
          );
      if (!mounted) return;
      _toast('Moved "${lead.name}" to ${target.name}.');
    } catch (e) {
      if (!mounted) return;
      _toast('Move failed: $e', isError: true);
    }
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _searchCtrl.dispose();
    _kanbanScrollCtrl.dispose();
    super.dispose();
  }

  void _handleDragUpdate(Offset globalPosition) {
    final ctx = _kanbanViewportKey.currentContext;
    if (ctx == null || !_kanbanScrollCtrl.hasClients) return;
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return;

    final local = box.globalToLocal(globalPosition);
    const edgeZone = 90.0;
    if (local.dx < edgeZone) {
      _startAutoScroll(-14.0);
    } else if (local.dx > box.size.width - edgeZone) {
      _startAutoScroll(14.0);
    } else {
      _stopAutoScroll();
    }
  }

  void _startAutoScroll(double velocity) {
    _autoScrollVelocity = velocity;
    if (_autoScrollTimer != null && _autoScrollTimer!.isActive) return;
    _autoScrollTimer = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) {
        if (!mounted || !_kanbanScrollCtrl.hasClients) {
          _stopAutoScroll();
          return;
        }
        final max = _kanbanScrollCtrl.position.maxScrollExtent;
        final next = (_kanbanScrollCtrl.offset + _autoScrollVelocity)
            .clamp(0.0, max);
        if (next != _kanbanScrollCtrl.offset) {
          _kanbanScrollCtrl.jumpTo(next);
        }
      },
    );
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
  }

  void _scrollKanbanBy(double delta) {
    if (!_kanbanScrollCtrl.hasClients) return;
    final target = (_kanbanScrollCtrl.offset + delta).clamp(
      0.0,
      _kanbanScrollCtrl.position.maxScrollExtent,
    );
    _kanbanScrollCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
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

  Future<void> _openCreateDialog(
    List<CrmStage> stages,
    List<AppUser> salesPersons, {
    CrmStage? initialStage,
  }) async {
    if (stages.isEmpty) {
      _toast('Initializing CRM stages, please try again.', isError: true);
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CreateLeadDialog(
        currentUser: widget.currentUser,
        stages: stages,
        salesPersons: salesPersons,
        initialStage: initialStage,
        onCreated: () => _toast('Lead created in Firestore.'),
      ),
    );
  }

  Future<void> _openAddStageDialog({CrmStage? existing}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StageFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        onSaved: (name, isEdit) => _toast(
          isEdit
              ? 'Stage "$name" updated.'
              : 'Stage "$name" added to pipeline.',
        ),
      ),
    );
  }

  Future<void> _deleteStage(CrmStage stage) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Pipeline Stage',
      message: 'Permanently delete stage "${stage.name}" from Firestore?',
      confirmLabel: 'Delete Stage',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref
          .read(crmServiceProvider)
          .deleteStage(stage.id, actor: widget.currentUser);
      _toast('Stage "${stage.name}" deleted.');
    } on CrmServiceException catch (e) {
      _toast(e.message, isError: true);
    } catch (e) {
      _toast('Failed to delete stage: $e', isError: true);
    }
  }

  Future<void> _deleteLead(CrmLead lead) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Lead',
      message:
          'Permanently delete lead "${lead.name}" (${lead.phone}) and its chatter history?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(crmServiceProvider).deleteLead(lead.id);
      _toast('Lead "${lead.name}" deleted from Firestore.');
    } catch (e) {
      _toast('Failed to delete lead: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final stagesAsync = ref.watch(crmStagesStreamProvider);
    final leadsAsync = ref.watch(crmLeadsStreamProvider);
    final salesPersons = _isBdmOrAdmin
        ? (ref.watch(salesPersonsProvider).value ?? const <AppUser>[])
        : const <AppUser>[];

    if (_selectedLead != null) {
      return CrmLeadDetailScreen(
        lead: _selectedLead!,
        stages: stagesAsync.value ?? const <CrmStage>[],
        currentUser: widget.currentUser,
        salesPersons: salesPersons,
        readOnly: _isReadOnly,
        includeBdmStages:
            widget.accessMode != CrmAccessMode.adminSalesPersonsReadOnly,
        onBack: () => setState(() => _selectedLead = null),
      );
    }

    if (stagesAsync.isLoading || leadsAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (stagesAsync.hasError || leadsAsync.hasError) {
      return EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load CRM',
        message: '${stagesAsync.error ?? leadsAsync.error}',
      );
    }

    final rawStages = stagesAsync.value ?? const <CrmStage>[];
    final stages = _resolveVisibleStages(rawStages);
    final allLeads = leadsAsync.value ?? const <CrmLead>[];
    final selectedStageName = _stageFilterId == null
        ? null
        : stages
            .where((s) => s.id == _stageFilterId)
            .map((s) => s.name.trim().toLowerCase())
            .firstOrNull;

    final filtered = allLeads.where((l) {
      final q = _search.trim().toLowerCase();
      final matchesSearch = q.isEmpty ||
          l.name.toLowerCase().contains(q) ||
          l.contactName.toLowerCase().contains(q) ||
          l.company.toLowerCase().contains(q) ||
          l.email.toLowerCase().contains(q) ||
          l.phone.toLowerCase().contains(q);
      final matchesStatus = _stageFilterId == null ||
          l.stageId == _stageFilterId ||
          (selectedStageName != null &&
              l.stageName.trim().toLowerCase() == selectedStageName);
      final matchesRating = _ratingFilter == null || l.rating == _ratingFilter;
      final matchesSalesPerson =
          _salesPersonFilter == null || l.assignedTo == _salesPersonFilter;
      final matchesMyCreated = !_onlyMyCreatedLeads ||
          l.createdBy == widget.currentUser.uid;
      final matchesCreatedDate = _createdDate == null ||
          (l.createdAt != null &&
              l.createdAt!.year == _createdDate!.year &&
              l.createdAt!.month == _createdDate!.month &&
              l.createdAt!.day == _createdDate!.day);
      return matchesSearch &&
          matchesStatus &&
          matchesRating &&
          matchesSalesPerson &&
          matchesMyCreated &&
          matchesCreatedDate;
    }).toList();

    return Padding(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildToolbar(stages, salesPersons, filtered.length),
          const SizedBox(height: 16),
          Expanded(
            child: _isKanban
                ? _buildKanbanView(stages, filtered, salesPersons)
                : _buildListView(filtered),
          ),
        ],
      ),
    );
  }

  List<CrmStage> _resolveVisibleStages(List<CrmStage> rawStages) {
    if (!_isBdmOrAdmin) {
      return rawStages
          .where((s) =>
              s.ownerId == widget.currentUser.uid &&
              !CrmService.isBdmOnlyStageName(s.name))
          .toList();
    }

    final bdmOnly = <CrmStage>[];
    final seenBdm = <String>{};
    for (final s in rawStages) {
      if (!CrmService.isBdmOnlyStageName(s.name)) continue;
      final lower = s.name.trim().toLowerCase();
      final key = (lower == 'advanced' || lower == 'advance')
          ? 'advanced'
          : 'completed';
      if (seenBdm.add(key)) {
        bdmOnly.add(s);
      }
    }

    final spStages = rawStages
        .where((s) => !CrmService.isBdmOnlyStageName(s.name))
        .toList();

    List<CrmStage> resolvedSp;
    if (_salesPersonFilter != null) {
      final specific =
          spStages.where((s) => s.ownerId == _salesPersonFilter).toList();
      resolvedSp = specific.isNotEmpty ? specific : _dedupeByName(spStages);
    } else {
      resolvedSp = _dedupeByName(spStages);
    }
    return [
      ...resolvedSp,
      if (widget.accessMode != CrmAccessMode.adminSalesPersonsReadOnly) ...bdmOnly,
    ];
  }

  List<CrmStage> _dedupeByName(List<CrmStage> list) {
    final seen = <String>{};
    final out = <CrmStage>[];
    // Prefer per-user stages over legacy empty-ownerId stages
    final ordered = [
      ...list.where((s) => s.ownerId.isNotEmpty),
      ...list.where((s) => s.ownerId.isEmpty),
    ];
    for (final s in ordered) {
      final key = s.name.trim().toLowerCase();
      if (seen.add(key)) {
        out.add(s);
      }
    }
    out.sort((a, b) => a.sequence.compareTo(b.sequence));
    return out;
  }

  Future<void> _pickCreatedDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: now.add(const Duration(days: 365)),
      initialDate: _createdDate ?? now,
      helpText: 'Select Lead Created Date',
    );
    if (picked != null && mounted) {
      setState(() {
        _createdDate = picked;
        _currentPage = 0;
      });
    }
  }

  Widget _buildToolbar(
    List<CrmStage> stages,
    List<AppUser> salesPersons,
    int count,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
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
                hintText: 'Search name, email, phone...',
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
            width: 185,
            child: DropdownButtonFormField<String?>(
              key: ValueKey(
                'stage_filter_${stages.map((s) => '${s.id}:${s.name}').join(",")}',
              ),
              isExpanded: true,
              initialValue: stages.any((s) => s.id == _stageFilterId)
                  ? _stageFilterId
                  : null,
              decoration: const InputDecoration(labelText: 'Lead Status'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All Stages', overflow: TextOverflow.ellipsis),
                ),
                for (final s in stages)
                  DropdownMenuItem<String?>(
                    value: s.id,
                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() {
                _stageFilterId = v;
                _currentPage = 0;
              }),
            ),
          ),
          SizedBox(
            width: 145,
            child: DropdownButtonFormField<CrmLeadRating?>(
              isExpanded: true,
              initialValue: _ratingFilter,
              decoration: const InputDecoration(labelText: 'Rating'),
              items: [
                const DropdownMenuItem<CrmLeadRating?>(
                  value: null,
                  child: Text('All Ratings', overflow: TextOverflow.ellipsis),
                ),
                for (final r in CrmLeadRating.values)
                  DropdownMenuItem(
                    value: r,
                    child: Text(r.label, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() {
                _ratingFilter = v;
                _currentPage = 0;
              }),
            ),
          ),
          if (_isBdmOrAdmin)
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String?>(
                isExpanded: true,
                initialValue: _salesPersonFilter,
                decoration: const InputDecoration(labelText: 'Sales Person'),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'All Sales Persons',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  for (final sp in salesPersons)
                    DropdownMenuItem<String?>(
                      value: sp.uid,
                      child: Text(sp.name, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _salesPersonFilter = v;
                  _currentPage = 0;
                }),
              ),
            ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (_isBdmOrAdmin)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _pickCreatedDate,
                            icon: const Icon(
                              Icons.calendar_today_rounded,
                              size: 16,
                            ),
                            label: Text(
                              _createdDate == null
                                  ? 'Created Date'
                                  : AppFormatters.date(_createdDate!),
                            ),
                          ),
                          if (_createdDate != null)
                            IconButton(
                              tooltip: 'Clear Date Filter',
                              onPressed: () => setState(() {
                                _createdDate = null;
                                _currentPage = 0;
                              }),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                        ],
                      ),
          if (widget.currentUser.role == UserRole.bdm && !_isReadOnly)
            FilterChip(
              avatar: const Icon(Icons.person_pin_rounded, size: 17),
              label: const Text('My Created Leads'),
              selected: _onlyMyCreatedLeads,
              onSelected: (v) => setState(() {
                _onlyMyCreatedLeads = v;
                _currentPage = 0;
              }),
            ),
          if (!_isBdm)
            OutlinedButton.icon(
              onPressed: _openAddStageDialog,
              icon: const Icon(Icons.view_column_outlined, size: 17),
              label: const Text('Add Stage'),
            ),
          if (!_isReadOnly)
            ElevatedButton.icon(
              onPressed: () => _openCreateDialog(stages, salesPersons),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New Lead'),
            ),
          StatusBadge(label: '$count Leads', color: AppTheme.primary),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(
                    value: true,
                    icon: Icon(Icons.view_kanban_rounded, size: 17),
                    label: Text('Kanban'),
                  ),
                  ButtonSegment(
                    value: false,
                    icon: Icon(Icons.table_rows_rounded, size: 17),
                    label: Text('List'),
                  ),
                ],
                selected: {_isKanban},
                onSelectionChanged: (sel) =>
                    setState(() => _isKanban = sel.first),
              ),
              if (_isKanban) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Scroll Left',
                      onPressed: () => _scrollKanbanBy(-330),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    IconButton(
                      tooltip: 'Scroll Right',
                      onPressed: () => _scrollKanbanBy(330),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildKanbanView(
    List<CrmStage> stages,
    List<CrmLead> leads,
    List<AppUser> salesPersons,
  ) {
    if (stages.isEmpty) {
      return const EmptyState(
        icon: Icons.view_kanban_rounded,
        title: 'Initializing pipeline stages...',
        message: 'Default TG NEXUS CRM stages are being created in Firestore.',
      );
    }

    return Scrollbar(
      controller: _kanbanScrollCtrl,
      thumbVisibility: true,
      interactive: true,
      child: Padding(
        key: _kanbanViewportKey,
        padding: const EdgeInsets.only(bottom: 14),
        child: ListView.separated(
          controller: _kanbanScrollCtrl,
          scrollDirection: Axis.horizontal,
          itemCount: stages.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 16),
          itemBuilder: (context, idx) {
            if (idx == stages.length) {
              if (_isBdm) return const SizedBox.shrink();
              return SizedBox(
                width: 240,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(240, 52),
                      backgroundColor: AppTheme.surface,
                    ),
                    onPressed: _openAddStageDialog,
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: const Text('Add Stage'),
                  ),
                ),
              );
            }

            final stage = stages[idx];
            final stageLower = stage.name.trim().toLowerCase();
            final stageLeads = leads
                .where(
                  (l) =>
                      l.stageId == stage.id ||
                      l.stageName.trim().toLowerCase() == stageLower ||
                      (_isSalesPersonBoard &&
                          stageLower == 'won' &&
                          CrmService.isBdmOnlyStageName(l.stageName)),
                )
                .toList();
            final stageTotal = stageLeads.fold<double>(
              0.0,
              (t, l) => t + l.expectedRevenue,
            );

            return DragTarget<CrmStage>(
              key: ValueKey('stage_col_${stage.id}'),
              onWillAcceptWithDetails: (details) =>
                  !_isReadOnly && details.data.id != stage.id,
              onAcceptWithDetails: (details) async {
                final reordered = List<CrmStage>.from(stages);
                final oldIdx =
                    reordered.indexWhere((s) => s.id == details.data.id);
                final newIdx = reordered.indexWhere((s) => s.id == stage.id);
                if (oldIdx == -1 || newIdx == -1) return;
                final moved = reordered.removeAt(oldIdx);
                reordered.insert(newIdx, moved);
                try {
                  await ref.read(crmServiceProvider).reorderStages(reordered);
                  _toast('Reordered stage "${moved.name}".');
                } catch (e) {
                  _toast('Reorder failed: $e', isError: true);
                }
              },
              builder: (context, stageCandidates, _) {
                final isStageHovering = stageCandidates.isNotEmpty;
                return DragTarget<CrmLead>(
                  onWillAcceptWithDetails: (details) =>
                      _canMoveLeadToStage(details.data, stage),
                  onAcceptWithDetails: (details) =>
                      _handleMoveLeadToStage(details.data, stage),
                  builder: (context, candidateData, rejectedData) {
                    final isHovering = candidateData.isNotEmpty;
                    final highlight = isHovering || isStageHovering;
                    final headerWidget = Container(
                      padding: const EdgeInsets.all(14),
                      decoration: const BoxDecoration(
                        color: AppTheme.surface,
                        border: Border(
                          bottom: BorderSide(color: AppTheme.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          if (!_isBdm) ...[
                            const Icon(
                              Icons.drag_indicator_rounded,
                              size: 17,
                              color: AppTheme.textMuted,
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              stage.name,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          StatusBadge(
                            label: '${stageLeads.length}',
                            color: stage.color,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AppFormatters.currency(stageTotal),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          if (!_isBdm)
                            PopupMenuButton<String>(
                              tooltip: 'Stage Actions',
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                size: 18,
                              ),
                              onSelected: (action) {
                                if (action == 'add_lead') {
                                  _openCreateDialog(
                                    stages,
                                    salesPersons,
                                    initialStage: stage,
                                  );
                                } else if (action == 'edit') {
                                  _openAddStageDialog(existing: stage);
                                } else if (action == 'delete') {
                                  _deleteStage(stage);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'add_lead',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.person_add_alt_1_rounded,
                                        size: 17,
                                        color: AppTheme.primary,
                                      ),
                                      SizedBox(width: 8),
                                      Text('Add Lead'),
                                    ],
                                  ),
                                ),
                                PopupMenuDivider(),
                                PopupMenuItem(
                                  value: 'edit',
                                  child: Text('Edit Stage'),
                                ),
                                PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    'Delete Stage',
                                    style: TextStyle(color: AppTheme.danger),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    );

                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      width: 310,
                      decoration: BoxDecoration(
                        color: highlight
                            ? stage.color.withValues(alpha: 0.08)
                            : AppTheme.surfaceSubtle,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: highlight ? stage.color : AppTheme.border,
                          width: highlight ? 2 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(height: 4, color: stage.color),
                            if (_isReadOnly)
                              headerWidget
                            else
                              Draggable<CrmStage>(
                                data: stage,
                                axis: Axis.horizontal,
                                onDragUpdate: (d) =>
                                    _handleDragUpdate(d.globalPosition),
                                onDragEnd: (_) => _stopAutoScroll(),
                                onDraggableCanceled: (_, _) => _stopAutoScroll(),
                                onDragCompleted: _stopAutoScroll,
                                feedback: Material(
                                  elevation: 8,
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 310,
                                    child: Opacity(
                                      opacity: 0.9,
                                      child: headerWidget,
                                    ),
                                  ),
                                ),
                                childWhenDragging: Opacity(
                                  opacity: 0.4,
                                  child: headerWidget,
                                ),
                                child: headerWidget,
                              ),
                            Expanded(
                              child: stageLeads.isEmpty
                                  ? Center(
                                      child: Text(
                                        isHovering
                                            ? 'Drop lead into ${stage.name}'
                                            : 'No leads in this stage',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: isHovering
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: isHovering
                                              ? stage.color
                                              : AppTheme.textMuted,
                                        ),
                                      ),
                                    )
                                  : ListView.separated(
                                      padding: const EdgeInsets.all(12),
                                      itemCount: stageLeads.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (_, cardIdx) {
                                        final lead = stageLeads[cardIdx];
                                        final moveTargets = stages
                                            .where(
                                              (s) => _canMoveLeadToStage(
                                                lead,
                                                s,
                                              ),
                                            )
                                            .toList();
                                        final card = _KanbanLeadCard(
                                          lead: lead,
                                          moveTargets: moveTargets,
                                          highlightAssigned:
                                              !_isBdm && lead.isAssignedByOther,
                                          showPaymentBadges:
                                              !_isSalesPersonBoard,
                                          canEdit: _canEditLeadDetails(lead),
                                          canDelete: _canDeleteLead(lead),
                                          onTap: () => setState(
                                            () => _selectedLead = lead,
                                          ),
                                          onEdit: () => setState(
                                            () => _selectedLead = lead,
                                          ),
                                          onDelete: () => _deleteLead(lead),
                                          onMoveStage: (target) =>
                                              _handleMoveLeadToStage(
                                            lead,
                                            target,
                                          ),
                                        );
                                        if (_isBdm && moveTargets.isEmpty) {
                                          return KeyedSubtree(
                                            key: ValueKey('lead_static_${lead.id}'),
                                            child: card,
                                          );
                                        }
                                        return Draggable<CrmLead>(
                                          key: ValueKey('lead_drag_${lead.id}'),
                                          data: lead,
                                          onDragUpdate: (d) =>
                                              _handleDragUpdate(d.globalPosition),
                                          onDragEnd: (_) => _stopAutoScroll(),
                                          onDraggableCanceled: (_, _) =>
                                              _stopAutoScroll(),
                                          onDragCompleted: _stopAutoScroll,
                                          feedback: Material(
                                            elevation: 8,
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            child: SizedBox(
                                              width: 286,
                                              child: Opacity(
                                                opacity: 0.92,
                                                child: card,
                                              ),
                                            ),
                                          ),
                                          childWhenDragging: Opacity(
                                            opacity: 0.35,
                                            child: card,
                                          ),
                                          child: card,
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildListView(List<CrmLead> leads) {
    if (leads.isEmpty) {
      return const EmptyState(
        icon: Icons.filter_list_off_rounded,
        title: 'No leads found',
        message: 'Create a new lead or adjust your search and filter criteria.',
      );
    }

    final totalPages = (leads.length / _rowsPerPage).ceil().clamp(1, 9999);
    final safePage = _currentPage.clamp(0, totalPages - 1);
    final pageItems =
        leads.skip(safePage * _rowsPerPage).take(_rowsPerPage).toList();

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: FullWidthTableContainer(
              minWidth: 960,
              child: DataTable(
                    headingRowColor:
                        WidgetStateProperty.all(AppTheme.surfaceSubtle),
                    columns: const [
                      DataColumn(label: Text('OPPORTUNITY')),
                      DataColumn(label: Text('CONTACT / PHONE')),
                      DataColumn(label: Text('STAGE')),
                      DataColumn(label: Text('STATUS')),
                      DataColumn(label: Text('EXPECTED REVENUE')),
                      DataColumn(label: Text('ASSIGNED TO')),
                      DataColumn(label: Text('ACTIONS')),
                    ],
                    rows: [
                      for (final lead in pageItems)
                        DataRow(
                          cells: [
                            DataCell(
                              InkWell(
                                onTap: () =>
                                    setState(() => _selectedLead = lead),
                                child: Text(
                                  lead.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primary,
                                  ),
                                ),
                              ),
                            ),
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    lead.contactName.isNotEmpty
                                        ? lead.contactName
                                        : lead.company,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    lead.phone,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            DataCell(
                              StatusBadge(
                                label: lead.stageName,
                                color: AppTheme.primary,
                              ),
                            ),
                            DataCell(
                              StatusBadge(
                                label: lead.isLost ? 'Lost' : lead.stageName,
                                color: lead.isLost
                                    ? AppTheme.danger
                                    : AppTheme.primary,
                              ),
                            ),
                            DataCell(
                              Text(
                                AppFormatters.currency(lead.expectedRevenue),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            DataCell(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    lead.assignedToName.isNotEmpty
                                        ? lead.assignedToName
                                        : lead.createdByName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    lead.isAssignedByOther
                                        ? lead.assignedByDisplay
                                        : 'Created by ${lead.createdByName.isNotEmpty ? lead.createdByName : lead.assignedToName}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: lead.isAssignedByOther && !_isBdm
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: lead.isAssignedByOther
                                          ? AppTheme.primary
                                          : AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            DataCell(
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Open Lead Details',
                                    onPressed: () =>
                                        setState(() => _selectedLead = lead),
                                    icon: const Icon(
                                      Icons.open_in_new_rounded,
                                      size: 18,
                                    ),
                                  ),
                                  if (_canDeleteLead(lead))
                                    IconButton(
                                      tooltip: 'Delete Lead',
                                      onPressed: () => _deleteLead(lead),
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
            totalItems: leads.length,
            currentPage: safePage,
            rowsPerPage: _rowsPerPage,
            onPageChanged: (p) => setState(() => _currentPage = p),
          ),
        ],
      ),
    );
  }
}

class _KanbanLeadCard extends StatelessWidget {
  const _KanbanLeadCard({
    required this.lead,
    required this.moveTargets,
    this.highlightAssigned = false,
    this.showPaymentBadges = true,
    required this.canEdit,
    required this.canDelete,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onMoveStage,
  });

  final CrmLead lead;
  final List<CrmStage> moveTargets;
  final bool highlightAssigned;
  final bool showPaymentBadges;
  final bool canEdit;
  final bool canDelete;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<CrmStage> onMoveStage;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlightAssigned
          ? const Color(0xFFF5F7FF)
          : AppTheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: lead.isLost
                  ? AppTheme.danger.withValues(alpha: 0.4)
                  : highlightAssigned
                      ? AppTheme.primary.withValues(alpha: 0.5)
                      : AppTheme.border,
              width: highlightAssigned ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      lead.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AppTheme.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (canEdit || canDelete || moveTargets.isNotEmpty)
                    PopupMenuButton<String>(
                      tooltip: 'Lead Actions',
                      icon: const Icon(Icons.more_vert_rounded, size: 18),
                      onSelected: (val) {
                        if (val == 'edit') {
                          onEdit();
                        } else if (val == 'delete') {
                          onDelete();
                        } else if (val.startsWith('stage:')) {
                          final stageId = val.substring(6);
                          final target =
                              moveTargets.firstWhere((s) => s.id == stageId);
                          onMoveStage(target);
                        }
                      },
                      itemBuilder: (_) => [
                        if (canEdit)
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit_outlined, size: 17),
                                SizedBox(width: 8),
                                Text('Edit Lead'),
                              ],
                            ),
                          ),
                        if (canDelete)
                          const PopupMenuItem(
                            value: 'delete',
                            child: Row(
                              children: [
                                Icon(
                                  Icons.delete_outline_rounded,
                                  size: 17,
                                  color: AppTheme.danger,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Delete Lead',
                                  style: TextStyle(color: AppTheme.danger),
                                ),
                              ],
                            ),
                          ),
                        if ((canEdit || canDelete) && moveTargets.isNotEmpty)
                          const PopupMenuDivider(),
                        for (final s in moveTargets)
                          PopupMenuItem(
                            value: 'stage:${s.id}',
                            child: Text('Move to ${s.name}'),
                          ),
                      ],
                    ),
                ],
              ),
              if (lead.company.isNotEmpty || lead.contactName.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    lead.company.isNotEmpty ? lead.company : lead.contactName,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              Row(
                children: [
                  ...List.generate(
                    3,
                    (i) => Icon(
                      i < lead.priority
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      size: 15,
                      color: i < lead.priority
                          ? const Color(0xFFF59E0B)
                          : AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (highlightAssigned)
                    StatusBadge(
                      label: lead.assignedByDisplay,
                      color: AppTheme.primary,
                    ),
                  if (lead.isLost)
                    const StatusBadge(
                      label: 'Lost',
                      color: AppTheme.danger,
                    ),
                  if (showPaymentBadges && lead.budgetAmount > 0)
                    StatusBadge(
                      label:
                          'Budget: ${AppFormatters.currency(lead.budgetAmount)}',
                      color: AppTheme.primary,
                    ),
                  if (showPaymentBadges &&
                      (lead.isAdvanced || lead.advanceAmount > 0))
                    StatusBadge(
                      label:
                          'Advanced: ${AppFormatters.currency(lead.advanceAmount)}',
                      color: const Color(0xFF0D9488),
                    ),
                  if (showPaymentBadges &&
                      (lead.isCompleted || lead.balanceAmount > 0))
                    StatusBadge(
                      label:
                          'Balance: ${AppFormatters.currency(lead.balanceAmount)}',
                      color: AppTheme.success,
                    ),
                  StatusBadge(
                    label: lead.rating.label,
                    color: lead.rating.color,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    lead.isAssignedByOther
                        ? Icons.assignment_ind_rounded
                        : Icons.person_outline_rounded,
                    size: 14,
                    color: highlightAssigned
                        ? AppTheme.primary
                        : AppTheme.textMuted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      lead.isAssignedByOther
                          ? '${lead.assignedToName} • ${lead.assignedByDisplay}'
                          : 'Created by ${lead.createdByName.isNotEmpty ? lead.createdByName : lead.assignedToName}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: highlightAssigned
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: highlightAssigned
                            ? AppTheme.primary
                            : AppTheme.textSecondary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (lead.activityDate != null) ...[
                    const Icon(
                      Icons.event_rounded,
                      size: 13,
                      color: AppTheme.primary,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      AppFormatters.date(lead.activityDate!),
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateLeadDialog extends ConsumerStatefulWidget {
  const _CreateLeadDialog({
    required this.currentUser,
    required this.stages,
    required this.salesPersons,
    this.initialStage,
    required this.onCreated,
  });

  final AppUser currentUser;
  final List<CrmStage> stages;
  final List<AppUser> salesPersons;
  final CrmStage? initialStage;
  final VoidCallback onCreated;

  @override
  ConsumerState<_CreateLeadDialog> createState() => _CreateLeadDialogState();
}

class _CreateLeadDialogState extends ConsumerState<_CreateLeadDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  final _companyCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _revenueCtrl = TextEditingController(text: '0');
  final _notesCtrl = TextEditingController();

  late CrmStage _stage;
  CrmLeadRating _rating = CrmLeadRating.warm;
  int _priority = 1;
  String _source = kCrmLeadSources.first;
  String _assignedTo = '';
  String _assignedToName = '';
  bool _submitting = false;
  String? _error;

  bool get _canAssign =>
      widget.currentUser.role == UserRole.bdm ||
      widget.currentUser.role == UserRole.admin;

  List<CrmStage> get _selectableStages =>
      widget.currentUser.role == UserRole.bdm
          ? widget.stages.where((s) {
              final lower = s.name.trim().toLowerCase();
              return lower != 'advanced' &&
                  lower != 'advance' &&
                  lower != 'completed';
            }).toList()
          : widget.stages;

  @override
  void initState() {
    super.initState();
    final allowed = _selectableStages;
    _stage = (widget.initialStage != null && allowed.contains(widget.initialStage))
        ? widget.initialStage!
        : (allowed.isNotEmpty ? allowed.first : widget.stages.first);
    if (widget.currentUser.role == UserRole.bdm) {
      if (widget.salesPersons.length == 1) {
        _assignedTo = widget.salesPersons.first.uid;
        _assignedToName = widget.salesPersons.first.name;
      } else {
        _assignedTo = '';
        _assignedToName = '';
      }
    } else {
      _assignedTo = widget.currentUser.uid;
      _assignedToName = widget.currentUser.name;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _companyCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _revenueCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await ref.read(crmServiceProvider).createLead(
            name: _nameCtrl.text,
            contactName: _contactCtrl.text,
            company: _companyCtrl.text,
            email: _emailCtrl.text,
            phone: _phoneCtrl.text,
            stage: _stage,
            leadStatus: CrmLeadStatus.newLead,
            rating: _rating,
            priority: _priority,
            expectedRevenue: double.tryParse(_revenueCtrl.text.trim()) ?? 0,
            probability: 20,
            leadSource: _source,
            assignedTo: _assignedTo,
            assignedToName: _assignedToName,
            creator: widget.currentUser,
            description: '',
            notes: _notesCtrl.text,
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onCreated();
      }
    } on CrmServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to create lead: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create New Lead'),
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
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Opportunity / Lead Name',
                  ),
                  validator: (v) => (v == null || v.trim().length < 2)
                      ? 'Minimum 2 characters'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _contactCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Contact Name'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _companyCtrl,
                        decoration: const InputDecoration(labelText: 'Company'),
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
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Phone *',
                          counterText: '',
                        ),
                        validator: (v) => (v == null || v.trim().length != 10)
                            ? 'Enter 10-digit mobile number (max 10)'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _emailCtrl,
                        decoration: const InputDecoration(labelText: 'Email'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _revenueCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Expected Revenue (INR)',
                          prefixText: '₹ ',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<CrmLeadRating>(
                        isExpanded: true,
                        initialValue: _rating,
                        decoration: const InputDecoration(labelText: 'Rating'),
                        items: [
                          for (final r in CrmLeadRating.values)
                            DropdownMenuItem(
                              value: r,
                              child: Text(
                                r.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _rating = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<CrmStage>(
                        isExpanded: true,
                        initialValue: _stage,
                        decoration: const InputDecoration(labelText: 'Stage'),
                        items: [
                          for (final s in _selectableStages)
                            DropdownMenuItem(
                              value: s,
                              child: Text(
                                s.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _stage = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _source,
                        decoration: const InputDecoration(labelText: 'Source'),
                        items: [
                          for (final src in kCrmLeadSources)
                            DropdownMenuItem(
                              value: src,
                              child: Text(src, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _source = v);
                        },
                      ),
                    ),
                  ],
                ),
                if (_canAssign && widget.salesPersons.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: widget.salesPersons.any((u) => u.uid == _assignedTo)
                        ? _assignedTo
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Assign to Sales Person *',
                    ),
                    hint: const Text('Select Sales Person'),
                    validator: (v) =>
                        (widget.currentUser.role == UserRole.bdm &&
                                (v == null || v.isEmpty))
                            ? 'Please select a Sales Person'
                            : null,
                    items: [
                      for (final sp in widget.salesPersons)
                        DropdownMenuItem(
                          value: sp.uid,
                          child: Text(
                            '${sp.name} (${sp.email})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (uid) {
                      if (uid == null) return;
                      final sp =
                          widget.salesPersons.firstWhere((u) => u.uid == uid);
                      setState(() {
                        _assignedTo = sp.uid;
                        _assignedToName = sp.name;
                      });
                    },
                  ),
                ] else if (_canAssign && widget.salesPersons.isEmpty) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'No active Sales Persons found. Create a Sales Person account before assigning.',
                    style: TextStyle(color: AppTheme.danger, fontSize: 12.5),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Text(
                      'Priority',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    for (var star = 1; star <= 3; star++)
                      IconButton(
                        tooltip: 'Priority $star',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 30),
                        onPressed: () => setState(() {
                          _priority = _priority == star ? 0 : star;
                        }),
                        icon: Icon(
                          star <= _priority
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: star <= _priority
                              ? const Color(0xFFF59E0B)
                              : AppTheme.textMuted,
                          size: 22,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Initial Notes'),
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
          child: Text(_submitting ? 'Creating...' : 'Create Lead'),
        ),
      ],
    );
  }
}

class _StageFormDialog extends ConsumerStatefulWidget {
  const _StageFormDialog({
    required this.currentUser,
    this.existing,
    required this.onSaved,
  });

  final AppUser currentUser;
  final CrmStage? existing;
  final void Function(String name, bool isEdit) onSaved;

  @override
  ConsumerState<_StageFormDialog> createState() => _StageFormDialogState();
}

class _StageFormDialogState extends ConsumerState<_StageFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late String _selectedColor;
  bool _manualColorPicked = false;
  bool _submitting = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  static const _colorPresets = [
    ('#EF4444', 'Red'),
    ('#F43F5E', 'Rose'),
    ('#F97316', 'Orange'),
    ('#F59E0B', 'Amber'),
    ('#EAB308', 'Yellow'),
    ('#10B981', 'Emerald'),
    ('#0D9488', 'Teal'),
    ('#06B6D4', 'Cyan'),
    ('#3B82F6', 'Blue'),
    ('#4F46E5', 'Indigo'),
    ('#8B5CF6', 'Purple'),
    ('#EC4899', 'Pink'),
    ('#64748B', 'Slate'),
  ];

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.name ?? '');
    _selectedColor = widget.existing?.colorHex ?? '#4F46E5';
    if (_isEdit) _manualColorPicked = true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _suggestColorForName(String raw) {
    if (_manualColorPicked) return;
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return;

    String? matched;
    if (lower.contains('lost') ||
        lower.contains('reject') ||
        lower.contains('cancel') ||
        lower.contains('drop')) {
      matched = '#EF4444'; // Red
    } else if (lower.contains('won') ||
        lower.contains('convert') ||
        lower.contains('close') ||
        lower.contains('done') ||
        lower.contains('success')) {
      matched = '#10B981'; // Emerald
    } else if (lower.contains('hold') ||
        lower.contains('wait') ||
        lower.contains('pending') ||
        lower.contains('review')) {
      matched = '#F59E0B'; // Amber
    } else if (lower.contains('follow') ||
        lower.contains('call') ||
        lower.contains('contact')) {
      matched = '#06B6D4'; // Cyan
    } else if (lower.contains('demo') ||
        lower.contains('meet') ||
        lower.contains('prop')) {
      matched = '#8B5CF6'; // Purple
    } else if (lower.contains('negot')) {
      matched = '#4F46E5'; // Indigo
    } else if (lower.contains('new') || lower.contains('lead')) {
      matched = '#3B82F6'; // Blue
    }

    if (matched != null && matched != _selectedColor) {
      setState(() => _selectedColor = matched!);
    }
  }

  Color _parseHex(String hex) {
    final cleaned = hex.replaceAll('#', '');
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    return parsed != null ? Color(parsed) : AppTheme.primary;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final name = _nameCtrl.text.trim();
      final svc = ref.read(crmServiceProvider);
      if (_isEdit) {
        await svc.updateStage(
          stage: widget.existing!,
          name: name,
          colorHex: _selectedColor,
          actor: widget.currentUser,
        );
      } else {
        await svc.createStage(
          name: name,
          colorHex: _selectedColor,
          actor: widget.currentUser,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(name, _isEdit);
      }
    } on CrmServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save stage: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Pipeline Stage' : 'Add Pipeline Stage'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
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
                onChanged: _suggestColorForName,
                decoration: const InputDecoration(
                  labelText: 'Stage Name',
                  hintText: 'e.g. Lost, Negotiation, Demo Scheduled',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Required' : null,
              ),
              const SizedBox(height: 14),
              const Text(
                'Accent Color (auto-suggested from stage name)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (hex, label) in _colorPresets)
                    ChoiceChip(
                      avatar: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: _parseHex(hex),
                          shape: BoxShape.circle,
                        ),
                      ),
                      label: Text(label),
                      selected: _selectedColor == hex,
                      onSelected: (_) => setState(() {
                        _selectedColor = hex;
                        _manualColorPicked = true;
                      }),
                    ),
                ],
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
          child: Text(
            _submitting
                ? 'Saving...'
                : (_isEdit ? 'Save Stage' : 'Add Stage'),
          ),
        ),
      ],
    );
  }
}
