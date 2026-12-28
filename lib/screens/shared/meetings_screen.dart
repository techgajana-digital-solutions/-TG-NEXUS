import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/meeting_model.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/meeting_service.dart';
import 'package:tg_nexus/utils/platform_actions.dart';
import 'package:tg_nexus/widgets/confirm_dialog.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class MeetingsScreen extends ConsumerStatefulWidget {
  const MeetingsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<MeetingsScreen> createState() => _MeetingsScreenState();
}

class _MeetingsScreenState extends ConsumerState<MeetingsScreen> {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
  MeetingStatus? _statusFilter;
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

  bool _looksLikeLink(String raw) {
    final s = raw.trim().toLowerCase();
    return s.startsWith('http://') ||
        s.startsWith('https://') ||
        s.contains('meet.google.') ||
        s.contains('zoom.us') ||
        s.contains('teams.microsoft.') ||
        s.startsWith('www.');
  }

  Future<void> _openMeetingLink(String raw) async {
    try {
      await openUrlPlatform(raw.trim());
    } catch (e) {
      _toast('Could not open meeting link: $e', isError: true);
    }
  }

  Future<void> _openForm({MeetingRecord? existing}) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MeetingFormDialog(
        currentUser: widget.currentUser,
        existing: existing,
        onSaved: (isEdit) => _toast(
          isEdit ? 'Meeting updated in Firestore.' : 'Meeting scheduled.',
        ),
      ),
    );
  }

  Future<void> _deleteMeeting(MeetingRecord meeting) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Meeting',
      message: 'Permanently delete meeting "${meeting.title}" from Firestore?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed) return;
    try {
      await ref.read(meetingServiceProvider).deleteMeeting(meeting.id);
      _toast('Meeting "${meeting.title}" deleted.');
    } catch (e) {
      _toast('Failed to delete meeting: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meetingsAsync = ref.watch(meetingsStreamProvider);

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
                      hintText: 'Search title, participants, location...',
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
                  child: DropdownButtonFormField<MeetingStatus?>(
                    isExpanded: true,
                    initialValue: _statusFilter,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: [
                      const DropdownMenuItem<MeetingStatus?>(
                        value: null,
                        child: Text(
                          'All Statuses',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final s in MeetingStatus.values)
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
                  label: const Text('Schedule Meeting'),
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
              child: meetingsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load meetings',
                  message: '$err',
                ),
                data: (meetings) {
                  final filtered = meetings.where((m) {
                    final q = _search.trim().toLowerCase();
                    final matchesSearch = q.isEmpty ||
                        m.title.toLowerCase().contains(q) ||
                        m.participants.toLowerCase().contains(q) ||
                        m.location.toLowerCase().contains(q);
                    final matchesStatus =
                        _statusFilter == null || m.status == _statusFilter;
                    return matchesSearch && matchesStatus;
                  }).toList();

                  if (filtered.isEmpty) {
                    return EmptyState(
                      icon: Icons.event_available_rounded,
                      title: meetings.isEmpty
                          ? 'No meetings scheduled'
                          : 'No matching meetings',
                      message: meetings.isEmpty
                          ? 'Schedule your first client or team meeting.'
                          : 'Try adjusting your search or status filter.',
                      action: ElevatedButton.icon(
                        onPressed: () => _openForm(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('Schedule Meeting'),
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
                          minWidth: 920,
                          child: DataTable(
                                headingRowColor: WidgetStateProperty.all(
                                  AppTheme.surfaceSubtle,
                                ),
                                columns: const [
                                  DataColumn(label: Text('DATE & TIME')),
                                  DataColumn(label: Text('TITLE')),
                                  DataColumn(label: Text('CREATED BY')),
                                  DataColumn(label: Text('MEETING LINK / LOCATION')),
                                  DataColumn(label: Text('STATUS')),
                                  DataColumn(label: Text('ACTIONS')),
                                ],
                                rows: [
                                  for (final m in pageItems)
                                    DataRow(
                                      cells: [
                                        DataCell(
                                          Text(
                                            AppFormatters.dateTime(m.dateTime),
                                          ),
                                        ),
                                        DataCell(
                                          Text(
                                            m.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              maxWidth: 180,
                                            ),
                                            child: Text(
                                              m.ownerName.isEmpty
                                                  ? '—'
                                                  : m.ownerName,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                        DataCell(
                                          m.location.trim().isEmpty
                                              ? const Text('—')
                                              : _looksLikeLink(m.location)
                                                  ? InkWell(
                                                      onTap: () =>
                                                          _openMeetingLink(
                                                        m.location,
                                                      ),
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          const Icon(
                                                            Icons
                                                                .videocam_outlined,
                                                            size: 16,
                                                            color: AppTheme
                                                                .primary,
                                                          ),
                                                          const SizedBox(
                                                              width: 6),
                                                          ConstrainedBox(
                                                            constraints:
                                                                const BoxConstraints(
                                                              maxWidth: 220,
                                                            ),
                                                            child: Text(
                                                              m.location,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                color: AppTheme
                                                                    .primary,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                decoration:
                                                                    TextDecoration
                                                                        .underline,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    )
                                                  : Text(m.location),
                                        ),
                                        DataCell(
                                          StatusBadge(
                                            label: m.status.label,
                                            color: m.status.color,
                                          ),
                                        ),
                                        DataCell(
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (_looksLikeLink(m.location))
                                                IconButton(
                                                  tooltip: 'Join Meeting Link',
                                                  onPressed: () =>
                                                      _openMeetingLink(
                                                    m.location,
                                                  ),
                                                  icon: const Icon(
                                                    Icons.open_in_new_rounded,
                                                    size: 18,
                                                    color: AppTheme.primary,
                                                  ),
                                                ),
                                              if (m.ownerId ==
                                                      widget.currentUser.uid ||
                                                  widget.currentUser.role ==
                                                      UserRole.admin) ...[
                                                IconButton(
                                                  tooltip: 'Edit Meeting',
                                                  onPressed: () =>
                                                      _openForm(existing: m),
                                                  icon: const Icon(
                                                    Icons.edit_outlined,
                                                    size: 19,
                                                  ),
                                                ),
                                                IconButton(
                                                  tooltip: 'Delete Meeting',
                                                  onPressed: () =>
                                                      _deleteMeeting(m),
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

class _MeetingFormDialog extends ConsumerStatefulWidget {
  const _MeetingFormDialog({
    required this.currentUser,
    this.existing,
    required this.onSaved,
  });

  final AppUser currentUser;
  final MeetingRecord? existing;
  final ValueChanged<bool> onSaved;

  @override
  ConsumerState<_MeetingFormDialog> createState() => _MeetingFormDialogState();
}

class _MeetingFormDialogState extends ConsumerState<_MeetingFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _locCtrl;
  late final TextEditingController _leadCtrl;
  late final TextEditingController _durCtrl;
  late final TextEditingController _participantsCtrl;

  late DateTime _dateTime;
  late MeetingStatus _status;
  String? _projectId;
  String? _projectName;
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
    final m = widget.existing;
    _titleCtrl = TextEditingController(text: m?.title ?? '');
    _descCtrl = TextEditingController(text: m?.description ?? '');
    _locCtrl = TextEditingController(text: m?.location ?? '');
    _leadCtrl = TextEditingController(text: m?.relatedLeadName ?? '');
    _durCtrl = TextEditingController(text: '${m?.durationMinutes ?? 30}');
    _participantsCtrl = TextEditingController(text: m?.participants ?? '');
    _dateTime = m?.dateTime ?? DateTime.now().add(const Duration(hours: 1));
    _status = m?.status ?? MeetingStatus.scheduled;
    _projectId = m?.projectId;
    _projectName = m?.projectName;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _locCtrl.dispose();
    _leadCtrl.dispose();
    _durCtrl.dispose();
    _participantsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _dateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dateTime),
    );
    if (t == null) return;
    setState(() {
      _dateTime = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    final dur = int.tryParse(_durCtrl.text.trim()) ?? 30;
    try {
      final svc = ref.read(meetingServiceProvider);
      if (_isEdit) {
        await svc.updateMeeting(
          id: widget.existing!.id,
          title: _titleCtrl.text,
          description: _descCtrl.text,
          dateTime: _dateTime,
          durationMinutes: dur,
          location: _locCtrl.text,
          participants: _participantsCtrl.text,
          status: _status,
          relatedLeadName: _leadCtrl.text,
          projectId: _projectId,
          projectName: _projectName,
        );
      } else {
        await svc.addMeeting(
          title: _titleCtrl.text,
          description: _descCtrl.text,
          dateTime: _dateTime,
          durationMinutes: dur,
          location: _locCtrl.text,
          participants: _participantsCtrl.text,
          status: _status,
          owner: widget.currentUser,
          relatedLeadName: _leadCtrl.text,
          projectId: _projectId,
          projectName: _projectName,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
        widget.onSaved(_isEdit);
      }
    } on MeetingServiceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to save meeting: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isEdit ? 'Edit Meeting' : 'Schedule Meeting'),
      content: SizedBox(
        width: 460,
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
                  decoration: const InputDecoration(labelText: 'Meeting Title'),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: InkWell(
                        onTap: _pickDateTime,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Date & Time',
                            suffixIcon:
                                Icon(Icons.calendar_today_outlined, size: 17),
                          ),
                          child: Text(AppFormatters.dateTime(_dateTime)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _durCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Minutes'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _locCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Location / Link',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<MeetingStatus>(
                        isExpanded: true,
                        initialValue: _status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: [
                          for (final s in MeetingStatus.values)
                            DropdownMenuItem(
                              value: s,
                              child: Text(
                                s.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_isTechRole) ...[
                  TextFormField(
                    controller: _participantsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Participants (Optional)',
                      hintText: 'e.g. PM, Lead Developer, Client',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Consumer(
                    builder: (context, ref, _) {
                      final projects = (_isMediaRole
                              ? ref.watch(mediaProjectsStreamProvider).value
                              : ref.watch(projectsStreamProvider).value) ??
                          const [];
                      return DropdownButtonFormField<String?>(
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
                          });
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _leadCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Related Lead / Client (Optional)',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Agenda / Notes'),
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
          child: Text(_submitting ? 'Saving...' : 'Save Meeting'),
        ),
      ],
    );
  }
}
