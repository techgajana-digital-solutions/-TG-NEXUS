import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/crm_service.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class CrmLeadDetailScreen extends ConsumerStatefulWidget {
  const CrmLeadDetailScreen({
    super.key,
    required this.lead,
    required this.stages,
    required this.currentUser,
    required this.salesPersons,
    required this.onBack,
    this.readOnly = false,
    this.includeBdmStages = true,
  });

  final CrmLead lead;
  final List<CrmStage> stages;
  final AppUser currentUser;
  final List<AppUser> salesPersons;
  final VoidCallback onBack;
  final bool readOnly;
  final bool includeBdmStages;

  @override
  ConsumerState<CrmLeadDetailScreen> createState() =>
      _CrmLeadDetailScreenState();
}

class _CrmLeadDetailScreenState extends ConsumerState<CrmLeadDetailScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _companyCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _revenueCtrl;
  late final TextEditingController _probCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _descCtrl;
  final _chatterCtrl = TextEditingController();

  late CrmLeadStatus _status;
  late CrmLeadRating _rating;
  late int _priority;
  late String _leadSource;
  late String _assignedTo;
  late String _assignedToName;
  DateTime? _expectedClosing;
  DateTime? _activityDate;

  String _composerType = 'note'; // 'note' | 'message'
  String _chatterFilter = 'all'; // 'all' | 'note' | 'message' | 'activity_log' | 'stage_change'
  bool _saving = false;
  bool _sendingChatter = false;

  bool get _isBdm =>
      widget.currentUser.role == UserRole.bdm || widget.readOnly;
  bool _canEditDetails(CrmLead liveLead) {
    if (widget.readOnly) return false;
    if (widget.currentUser.role == UserRole.admin) return true;
    return liveLead.createdBy == widget.currentUser.uid;
  }

  bool _canMoveToStage(CrmLead liveLead, CrmStage target) {
    if (widget.readOnly) return false;
    if (liveLead.stageId == target.id) return false;
    if (!_isBdm) {
      if (CrmService.isBdmOnlyStageName(liveLead.stageName)) return false;
      return true;
    }
    final cur = liveLead.stageName.trim().toLowerCase();
    final dst = target.name.trim().toLowerCase();
    if (cur == 'won') return dst == 'advanced' || dst == 'advance';
    if (cur == 'advanced' || cur == 'advance') return dst == 'completed';
    return false;
  }

  Future<BdmPaymentResult?> _promptPaymentDialog({
    required CrmLead lead,
    required bool isCompletedStep,
  }) =>
      showBdmPaymentDialog(
        context,
        lead: lead,
        isCompletedStep: isCompletedStep,
      );

  @override
  void initState() {
    super.initState();
    final l = widget.lead;
    _nameCtrl = TextEditingController(text: l.name);
    _contactCtrl = TextEditingController(text: l.contactName);
    _companyCtrl = TextEditingController(text: l.company);
    _emailCtrl = TextEditingController(text: l.email);
    _phoneCtrl = TextEditingController(text: l.phone);
    _revenueCtrl = TextEditingController(
      text: l.expectedRevenue > 0 ? l.expectedRevenue.toStringAsFixed(0) : '0',
    );
    _probCtrl = TextEditingController(text: '${l.probability}');
    _notesCtrl = TextEditingController(text: l.notes);
    _descCtrl = TextEditingController(text: l.description);

    _status = l.leadStatus;
    _rating = l.rating;
    _priority = l.priority;
    _leadSource = kCrmLeadSources.contains(l.leadSource)
        ? l.leadSource
        : kCrmLeadSources.first;
    _assignedTo = l.assignedTo;
    _assignedToName = l.assignedToName;
    _expectedClosing = l.expectedClosing;
    _activityDate = l.activityDate;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _companyCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _revenueCtrl.dispose();
    _probCtrl.dispose();
    _notesCtrl.dispose();
    _descCtrl.dispose();
    _chatterCtrl.dispose();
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

  Future<void> _saveDetails(CrmLead liveLead) async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(crmServiceProvider).updateLead(
            existing: liveLead,
            name: _nameCtrl.text,
            contactName: _contactCtrl.text,
            company: _companyCtrl.text,
            email: _emailCtrl.text,
            phone: _phoneCtrl.text,
            leadStatus: _status,
            rating: _rating,
            priority: _priority,
            expectedRevenue: double.tryParse(_revenueCtrl.text.trim()) ?? 0,
            probability: int.tryParse(_probCtrl.text.trim()) ?? 50,
            leadSource: _leadSource,
            assignedTo: _assignedTo,
            assignedToName: _assignedToName,
            description: _descCtrl.text,
            notes: _notesCtrl.text,
            actor: widget.currentUser,
            expectedClosing: _expectedClosing,
            activityDate: _activityDate,
          );
      _toast('Lead details saved to Firestore.');
    } catch (e) {
      _toast('Failed to save lead: $e', isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _moveStage(CrmLead liveLead, CrmStage stage) async {
    if (!_canMoveToStage(liveLead, stage)) {
      _toast(
        'BDM can only move Won leads to Advanced, and Advanced leads to Completed.',
        isError: true,
      );
      return;
    }

    final lowerTarget = stage.name.trim().toLowerCase();
    final isAdvancedTarget =
        lowerTarget == 'advanced' || lowerTarget == 'advance';
    final isCompletedTarget = lowerTarget == 'completed';
    double? budgetAmount;
    double? advanceAmount;
    double? balanceAmount;
    String? reason;

    if (isAdvancedTarget) {
      final res = await _promptPaymentDialog(
        lead: liveLead,
        isCompletedStep: false,
      );
      if (res == null || !mounted) return;
      budgetAmount = res.budgetAmount;
      advanceAmount = res.amount;
      reason = res.reason;
    } else if (isCompletedTarget) {
      final res = await _promptPaymentDialog(
        lead: liveLead,
        isCompletedStep: true,
      );
      if (res == null || !mounted) return;
      balanceAmount = res.amount;
      reason = res.reason;
    } else {
      reason = await showStageReasonDialog(
        context,
        lead: liveLead,
        targetStage: stage,
      );
      if (reason == null || !mounted) return;
    }

    try {
      await ref.read(crmServiceProvider).moveLeadStage(
            lead: liveLead,
            targetStage: stage,
            actor: widget.currentUser,
            budgetAmount: budgetAmount,
            advanceAmount: advanceAmount,
            balanceAmount: balanceAmount,
            reason: reason,
          );
      if (!mounted) return;
      _toast('Moved to ${stage.name}');
    } catch (e) {
      if (!mounted) return;
      _toast('Failed to update stage: $e', isError: true);
    }
  }

  Future<void> _markLost(CrmLead liveLead) async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark Lead as Lost'),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: reasonCtrl,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Lost Reason',
              hintText: 'Why was this opportunity lost?',
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            onPressed: () => Navigator.of(ctx).pop(reasonCtrl.text.trim()),
            child: const Text('Confirm Lost'),
          ),
        ],
      ),
    );
    if (reason == null || reason.isEmpty) return;

    try {
      await ref.read(crmServiceProvider).markLeadLost(
            lead: liveLead,
            reason: reason,
            actor: widget.currentUser,
          );
      _toast('Lead marked as Lost.');
      if (widget.currentUser.role == UserRole.salesPerson) {
        widget.onBack();
      }
    } catch (e) {
      _toast('Error: $e', isError: true);
    }
  }

  Future<void> _sendChatter() async {
    final text = _chatterCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _sendingChatter = true);
    try {
      await ref.read(crmServiceProvider).addChatterItem(
            leadId: widget.lead.id,
            type: _composerType,
            content: text,
            sender: widget.currentUser,
          );
      _chatterCtrl.clear();
    } catch (e) {
      _toast('Failed to post: $e', isError: true);
    } finally {
      if (mounted) setState(() => _sendingChatter = false);
    }
  }

  Future<void> _openScheduleActivityDialog(CrmLead liveLead) async {
    final subjectCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    var activityType = 'Call';
    var dueDateTime = DateTime.now().add(const Duration(hours: 2));
    var submitting = false;
    String? error;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Schedule Activity'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (error != null) ...[
                  Text(
                    error!,
                    style: const TextStyle(color: AppTheme.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 10),
                ],
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: activityType,
                  decoration: const InputDecoration(labelText: 'Activity Type'),
                  items: const [
                    DropdownMenuItem(value: 'Call', child: Text('Call')),
                    DropdownMenuItem(value: 'Meeting', child: Text('Meeting')),
                    DropdownMenuItem(
                      value: 'Follow-Up',
                      child: Text('Follow-Up'),
                    ),
                    DropdownMenuItem(value: 'Task', child: Text('Task')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => activityType = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: subjectCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Summary / Subject *',
                    hintText: 'e.g. Follow-up call regarding quote',
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: dueDateTime,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (d == null || !ctx.mounted) return;
                    final t = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(dueDateTime),
                    );
                    if (t == null) return;
                    setDialogState(() {
                      dueDateTime = DateTime(
                        d.year,
                        d.month,
                        d.day,
                        t.hour,
                        t.minute,
                      );
                    });
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Due Date & Time',
                      suffixIcon:
                          Icon(Icons.calendar_today_outlined, size: 17),
                    ),
                    child: Text(AppFormatters.dateTime(dueDateTime)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration:
                      const InputDecoration(labelText: 'Notes (Optional)'),
                ),
              ],
            ),
          ),
          actions: [
            OutlinedButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      if (subjectCtrl.text.trim().isEmpty) {
                        setDialogState(
                          () => error = 'Activity subject is required.',
                        );
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        error = null;
                      });
                      try {
                        await ref
                            .read(crmServiceProvider)
                            .scheduleLeadActivity(
                              leadId: liveLead.id,
                              activityType: activityType,
                              subject: subjectCtrl.text,
                              dueDateTime: dueDateTime,
                              dueFormatted: AppFormatters.dateTime(dueDateTime),
                              notes: notesCtrl.text,
                              actor: widget.currentUser,
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                        setState(() => _activityDate = dueDateTime);
                        _toast('Activity "$activityType" scheduled.');
                      } catch (e) {
                        setDialogState(() {
                          submitting = false;
                          error = 'Failed to schedule: $e';
                        });
                      }
                    },
              child: Text(submitting ? 'Scheduling...' : 'Schedule'),
            ),
          ],
        ),
      ),
    );
  }

  List<CrmStage> _resolveDetailStages(
    List<CrmStage> rawStages,
    CrmLead liveLead,
  ) {
    if (widget.currentUser.role == UserRole.salesPerson) {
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
      if (seenBdm.add(key)) bdmOnly.add(s);
    }

    final spAll = rawStages
        .where((s) => !CrmService.isBdmOnlyStageName(s.name))
        .toList();
    final ownerStages = liveLead.assignedTo.isNotEmpty
        ? spAll.where((s) => s.ownerId == liveLead.assignedTo).toList()
        : <CrmStage>[];

    final List<CrmStage> resolvedSp;
    if (ownerStages.isNotEmpty) {
      resolvedSp = ownerStages;
    } else {
      final seen = <String>{};
      resolvedSp = [];
      for (final s in [
        ...spAll.where((s) => s.ownerId.isNotEmpty),
        ...spAll.where((s) => s.ownerId.isEmpty),
      ]) {
        if (seen.add(s.name.trim().toLowerCase())) {
          resolvedSp.add(s);
        }
      }
      resolvedSp.sort((a, b) => a.sequence.compareTo(b.sequence));
    }

    return [
      ...resolvedSp,
      if (widget.includeBdmStages) ...bdmOnly,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final leadsAsync = ref.watch(crmLeadsStreamProvider);
    final rawStages =
        ref.watch(crmStagesStreamProvider).value ?? widget.stages;
    final liveLead = leadsAsync.value?.firstWhere(
          (l) => l.id == widget.lead.id,
          orElse: () => widget.lead,
        ) ??
        widget.lead;
    final liveStages = _resolveDetailStages(rawStages, liveLead);

    final chatterAsync = ref.watch(crmChatterStreamProvider(liveLead.id));

    return Padding(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Action & Stage Bar (matching ADN LeadDetailView)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.cardShadow,
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: widget.onBack,
                      icon: const Icon(Icons.arrow_back_rounded, size: 17),
                      label: const Text('Pipeline'),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          liveLead.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          'Created by ${liveLead.createdByName} • '
                          '${liveLead.createdAt != null ? AppFormatters.date(liveLead.createdAt!) : "—"}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final stage in liveStages)
                    ChoiceChip(
                      label: Text(stage.name),
                      selected: liveLead.stageId == stage.id ||
                          liveLead.stageName.trim().toLowerCase() ==
                              stage.name.trim().toLowerCase() ||
                          ((widget.currentUser.role == UserRole.salesPerson ||
                                  !widget.includeBdmStages) &&
                              stage.name.trim().toLowerCase() == 'won' &&
                              CrmService.isBdmOnlyStageName(
                                liveLead.stageName,
                              )),
                      selectedColor: stage.color.withValues(alpha: 0.16),
                      onSelected: (_) => _moveStage(liveLead, stage),
                    ),
                    const SizedBox(width: 6),
                    if (widget.currentUser.role != UserRole.salesPerson &&
                        widget.includeBdmStages) ...[
                      if (liveLead.budgetAmount > 0) ...[
                        StatusBadge(
                          label:
                              'Budget: ${AppFormatters.currency(liveLead.budgetAmount)}',
                          color: AppTheme.primary,
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (liveLead.isAdvanced || liveLead.advanceAmount > 0) ...[
                        StatusBadge(
                          label:
                              'Advanced: ${AppFormatters.currency(liveLead.advanceAmount)}',
                          color: const Color(0xFF0D9488),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (liveLead.isCompleted ||
                          liveLead.balanceAmount > 0) ...[
                        StatusBadge(
                          label:
                              'Balance: ${AppFormatters.currency(liveLead.balanceAmount)}',
                          color: AppTheme.success,
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                    if (!liveLead.isLost && !_isBdm)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.danger,
                          side: const BorderSide(color: AppTheme.danger),
                        ),
                        onPressed: () => _markLost(liveLead),
                        icon: const Icon(Icons.cancel_outlined, size: 17),
                        label: const Text('Mark Lost'),
                      )
                    else if (liveLead.isLost)
                      const StatusBadge(label: 'Lost', color: AppTheme.danger),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final sideBySide = constraints.maxWidth >= 900;
                final leftPanel = _buildLeftDetailsPanel(liveLead, liveStages);
                final rightPanel = _buildRightChatterPanel(
                  liveLead,
                  chatterAsync,
                );

                if (sideBySide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 3, child: leftPanel),
                      const SizedBox(width: 18),
                      Expanded(flex: 2, child: rightPanel),
                    ],
                  );
                }
                return SingleChildScrollView(
                  child: Column(
                    children: [
                      leftPanel,
                      const SizedBox(height: 16),
                      SizedBox(height: 440, child: rightPanel),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftDetailsPanel(CrmLead liveLead, List<CrmStage> liveStages) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _formKey,
        child: AbsorbPointer(
          absorbing: !_canEditDetails(liveLead),
          child: SingleChildScrollView(
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Lead Information',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  // Star priority selector
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(3, (idx) {
                      final star = idx + 1;
                      return IconButton(
                        tooltip: 'Priority $star',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28),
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
                          size: 21,
                        ),
                      );
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Opportunity / Lead Name',
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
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
                      controller: _contactCtrl,
                      decoration:
                          const InputDecoration(labelText: 'Contact Person'),
                    ),
                  ),
                  const SizedBox(width: 12),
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
                        labelText: 'Phone',
                        counterText: '',
                      ),
                      validator: (v) => (v == null || v.trim().length != 10)
                          ? 'Enter 10-digit mobile number (max 10)'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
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
                    child: TextFormField(
                      controller: _revenueCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Expected Revenue (INR)',
                        prefixText: '₹ ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey(
                        'detail_stage_${liveLead.stageId}_${liveStages.map((s) => '${s.id}:${s.name}').join(",")}',
                      ),
                      isExpanded: true,
                      initialValue: liveStages.any((s) => s.id == liveLead.stageId)
                          ? liveLead.stageId
                          : (liveStages.isNotEmpty ? liveStages.first.id : null),
                      decoration: const InputDecoration(labelText: 'Lead Status'),
                      items: [
                        for (final s in liveStages)
                          DropdownMenuItem(
                            value: s.id,
                            child: Text(s.name, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (stageId) {
                        if (stageId == null) return;
                        final target =
                            liveStages.firstWhere((s) => s.id == stageId);
                        _moveStage(liveLead, target);
                      },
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
                            child: Text(r.label, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _rating = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _leadSource,
                      decoration: const InputDecoration(labelText: 'Source'),
                      items: [
                        for (final src in kCrmLeadSources)
                          DropdownMenuItem(
                            value: src,
                            child: Text(src, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _leadSource = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _activityDate ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() => _activityDate = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Next Follow-up Date',
                          suffixIcon:
                              Icon(Icons.calendar_today_outlined, size: 17),
                        ),
                        child: Text(
                          _activityDate != null
                              ? AppFormatters.date(_activityDate!)
                              : 'Not scheduled',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _expectedClosing ?? DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() => _expectedClosing = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Expected Closing',
                          suffixIcon: Icon(Icons.event_outlined, size: 17),
                        ),
                        child: Text(
                          _expectedClosing != null
                              ? AppFormatters.date(_expectedClosing!)
                              : 'Not set',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_canEditDetails(liveLead) &&
                  (widget.currentUser.role == UserRole.bdm ||
                      widget.currentUser.role == UserRole.admin) &&
                  widget.salesPersons.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: widget.salesPersons.any((u) => u.uid == _assignedTo)
                      ? _assignedTo
                      : null,
                  decoration:
                      const InputDecoration(labelText: 'Assigned Sales Person'),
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
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Follow-up Notes'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              if (_canEditDetails(liveLead)) ...[
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : () => _saveDetails(liveLead),
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: Text(_saving ? 'Saving...' : 'Save Changes'),
                  ),
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _buildRightChatterPanel(
    CrmLead liveLead,
    AsyncValue<List<CrmChatterItem>> chatterAsync,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.cardRadius),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Chatter & Activity History',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          if (_isBdm) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _chatterFilter == 'all',
                  onSelected: (_) => setState(() => _chatterFilter = 'all'),
                ),
                ChoiceChip(
                  label: const Text('Log Note'),
                  selected: _chatterFilter == 'note',
                  onSelected: (_) => setState(() => _chatterFilter = 'note'),
                ),
                ChoiceChip(
                  label: const Text('Messages'),
                  selected: _chatterFilter == 'message',
                  onSelected: (_) => setState(() => _chatterFilter = 'message'),
                ),
                ChoiceChip(
                  label: const Text('Activity'),
                  selected: _chatterFilter == 'activity_log',
                  onSelected: (_) =>
                      setState(() => _chatterFilter = 'activity_log'),
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: const Text('Stage Reasons'),
                  selected: _chatterFilter == 'stage_change',
                  onSelected: (_) =>
                      setState(() => _chatterFilter = 'stage_change'),
                ),
              ],
            ),
          ],
          if (!_isBdm) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Log Note'),
                  selected:
                      _composerType == 'note' && _chatterFilter != 'stage_change',
                  onSelected: (_) => setState(() {
                    _composerType = 'note';
                    _chatterFilter = 'all';
                  }),
                ),
                ChoiceChip(
                  label: const Text('Send Message'),
                  selected: _composerType == 'message' &&
                      _chatterFilter != 'stage_change',
                  onSelected: (_) => setState(() {
                    _composerType = 'message';
                    _chatterFilter = 'all';
                  }),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openScheduleActivityDialog(liveLead),
                  icon: const Icon(Icons.event_available_outlined, size: 17),
                  label: const Text('Activity'),
                ),
                FilterChip(
                  avatar: const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: const Text('Stage Reasons'),
                  selected: _chatterFilter == 'stage_change',
                  onSelected: (v) => setState(
                    () => _chatterFilter = v ? 'stage_change' : 'all',
                  ),
                ),
              ],
            ),
            if (_chatterFilter != 'stage_change') ...[
              const SizedBox(height: 10),
              TextField(
                controller: _chatterCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: _composerType == 'note'
                      ? 'Add an internal follow-up note...'
                      : 'Log a customer communication message...',
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: _sendingChatter ? null : _sendChatter,
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: Text(
                    _composerType == 'note' ? 'Add Note' : 'Log Message',
                  ),
                ),
              ),
            ],
          ],
          const Divider(height: 22),
          Expanded(
            child: chatterAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('Error: $err')),
              data: (items) {
                final visibleItems = switch (_chatterFilter) {
                  'note' => items
                      .where((i) => i.type == 'note' || i.type == 'lead_created')
                      .toList(),
                  'message' =>
                      items.where((i) => i.type == 'message').toList(),
                  'activity_log' =>
                      items.where((i) => i.type == 'activity_log').toList(),
                  'stage_change' =>
                      items.where((i) => i.type == 'stage_change').toList(),
                  _ => items,
                };
                if (visibleItems.isEmpty) {
                  return Center(
                    child: Text(
                      _chatterFilter == 'all'
                          ? 'No activity logged yet.'
                          : 'No entries found for this filter.',
                      style: const TextStyle(color: AppTheme.textMuted),
                    ),
                  );
                }
                return ListView.separated(
                  itemCount: visibleItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) {
                    final item = visibleItems[visibleItems.length - 1 - idx];
                    final isStage = item.type == 'stage_change' ||
                        item.type == 'status_change';
                    return Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: isStage
                            ? AppTheme.primaryLight
                            : AppTheme.surfaceSubtle,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                item.senderName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(width: 8),
                              StatusBadge(
                                label: item.type.replaceAll('_', ' '),
                                color: isStage
                                    ? AppTheme.primary
                                    : AppTheme.textSecondary,
                              ),
                              const Spacer(),
                              Text(
                                item.createdAt != null
                                    ? AppFormatters.dateTime(item.createdAt!)
                                    : '',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (item.type == 'stage_change' &&
                              (item.oldStage ?? '').isNotEmpty &&
                              (item.newStage ?? '').isNotEmpty) ...[
                            Text(
                              '${item.oldStage} → ${item.newStage}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primary,
                              ),
                            ),
                            if ((item.reason ?? '').isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Reason: ${item.reason}',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ] else ...[
                              const SizedBox(height: 3),
                              Text(
                                item.content,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ],
                          ] else
                            Text(
                              item.content,
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class BdmPaymentResult {
  const BdmPaymentResult({
    this.budgetAmount,
    required this.amount,
    this.reason,
  });

  final double? budgetAmount;
  final double amount;
  final String? reason;
}

Future<String?> showStageReasonDialog(
  BuildContext context, {
  required CrmLead lead,
  required CrmStage targetStage,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _StageReasonDialog(
      lead: lead,
      targetStage: targetStage,
    ),
  );
}

class _StageReasonDialog extends StatefulWidget {
  const _StageReasonDialog({
    required this.lead,
    required this.targetStage,
  });

  final CrmLead lead;
  final CrmStage targetStage;

  @override
  State<_StageReasonDialog> createState() => _StageReasonDialogState();
}

class _StageReasonDialogState extends State<_StageReasonDialog> {
  final _formKey = GlobalKey<FormState>();
  final _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'Move Stage: ${widget.lead.stageName} → ${widget.targetStage.name}',
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lead: ${widget.lead.name}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonCtrl,
                autofocus: true,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText:
                      'Reason for moving to ${widget.targetStage.name} *',
                  hintText:
                      'Explain why this lead is moving from ${widget.lead.stageName} to ${widget.targetStage.name}...',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Please enter a reason for this stage change'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(_reasonCtrl.text.trim());
          },
          child: const Text('Confirm Move'),
        ),
      ],
    );
  }
}

Future<BdmPaymentResult?> showBdmPaymentDialog(
  BuildContext context, {
  required CrmLead lead,
  required bool isCompletedStep,
}) {
  return showDialog<BdmPaymentResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _BdmPaymentAmountDialog(
      lead: lead,
      isCompletedStep: isCompletedStep,
    ),
  );
}

class _BdmPaymentAmountDialog extends StatefulWidget {
  const _BdmPaymentAmountDialog({
    required this.lead,
    required this.isCompletedStep,
  });

  final CrmLead lead;
  final bool isCompletedStep;

  @override
  State<_BdmPaymentAmountDialog> createState() =>
      _BdmPaymentAmountDialogState();
}

class _BdmPaymentAmountDialogState extends State<_BdmPaymentAmountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _budgetCtrl;
  late final TextEditingController _ctrl;
  late final TextEditingController _reasonCtrl;
  late final double? _remaining;
  late final bool _allowZero;

  @override
  void initState() {
    super.initState();
    final lead = widget.lead;
    _remaining = lead.budgetAmount > 0
        ? (lead.budgetAmount - lead.advanceAmount).clamp(0.0, double.infinity)
        : null;
    _allowZero =
        widget.isCompletedStep && _remaining != null && _remaining == 0;
    _budgetCtrl = TextEditingController(
      text: lead.budgetAmount > 0 ? lead.budgetAmount.toStringAsFixed(0) : '',
    );
    _ctrl = TextEditingController(
      text: widget.isCompletedStep
          ? (_remaining != null ? _remaining.toStringAsFixed(0) : '')
          : '',
    );
    _reasonCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _budgetCtrl.dispose();
    _ctrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  void _close([BdmPaymentResult? value]) {
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final lead = widget.lead;
    final isCompleted = widget.isCompletedStep;
    return AlertDialog(
      title: Text(
        isCompleted
            ? 'Enter Balance Amount'
            : 'Enter Budget & Advance Amount',
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Lead: ${lead.name} (${lead.contactName.isNotEmpty ? lead.contactName : lead.phone})',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
              if (isCompleted) ...[
                if (lead.budgetAmount > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Budget Amount: ${AppFormatters.currency(lead.budgetAmount)}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'Previous Advance Paid: ${AppFormatters.currency(lead.advanceAmount)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0D9488),
                  ),
                ),
              ] else ...[
                const SizedBox(height: 14),
                TextFormField(
                  controller: _budgetCtrl,
                  autofocus: true,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Budget Amount (INR) *',
                    prefixText: '₹ ',
                  ),
                  validator: (v) {
                    final parsed = double.tryParse(v?.trim() ?? '');
                    if (parsed == null || parsed <= 0) {
                      return 'Enter a valid budget greater than 0';
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 14),
              TextFormField(
                controller: _ctrl,
                autofocus: isCompleted,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: isCompleted
                      ? 'Balance Amount (INR) *'
                      : 'Advance Amount (INR) *',
                  prefixText: '₹ ',
                ),
                validator: (v) {
                  final parsed = double.tryParse(v?.trim() ?? '');
                  if (parsed == null) return 'Enter a valid amount';
                  if (!_allowZero && parsed <= 0) {
                    return 'Amount must be greater than 0';
                  }
                  if (_allowZero && parsed < 0) {
                    return 'Amount cannot be negative';
                  }
                  if (!isCompleted) {
                    final budget = double.tryParse(_budgetCtrl.text.trim());
                    if (budget != null && budget > 0 && parsed > budget) {
                      return 'Cannot exceed budget (${AppFormatters.currency(budget)})';
                    }
                  }
                  if (isCompleted &&
                      _remaining != null &&
                      parsed > _remaining) {
                    return 'Cannot exceed remaining balance (${AppFormatters.currency(_remaining)})';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _reasonCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText:
                      'Reason for moving to ${isCompleted ? 'Completed' : 'Advanced'} *',
                  hintText: 'Enter reason or remarks for this stage transition...',
                ),
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Please enter a reason'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => _close(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            _close(
              BdmPaymentResult(
                budgetAmount:
                    isCompleted ? null : double.parse(_budgetCtrl.text.trim()),
                amount: double.parse(_ctrl.text.trim()),
                reason: _reasonCtrl.text.trim(),
              ),
            );
          },
          child: Text(
            isCompleted ? 'Move to Completed' : 'Move to Advanced',
          ),
        ),
      ],
    );
  }
}
