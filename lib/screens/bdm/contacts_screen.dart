import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/models/crm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/services/crm_service.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/status_badge.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

enum _ContactTypeFilter {
  all('All Records'),
  crmLeads('CRM Leads'),
  completedLeads('Completed Leads'),
  bdmAssigned('BDM Assigned Leads'),
  salesCreated('Sales Person Leads');

  const _ContactTypeFilter(this.label);
  final String label;
}

class _UnifiedContactItem {
  const _UnifiedContactItem.manual(ContactRecord c)
      : contact = c,
        lead = null;

  const _UnifiedContactItem.lead(CrmLead l)
      : lead = l,
        contact = null;

  final ContactRecord? contact;
  final CrmLead? lead;

  bool get isLead => lead != null;

  String get displayName {
    if (lead != null) {
      return lead!.contactName.isNotEmpty ? lead!.contactName : lead!.name;
    }
    return contact!.name;
  }

  String get subtitle {
    if (lead != null) {
      return lead!.contactName.isNotEmpty ? 'Lead: ${lead!.name}' : '';
    }
    return contact!.designation;
  }

  String get company => lead?.company ?? contact!.company;
  String get phone => lead?.phone ?? contact!.phone;
  String get email => lead?.email ?? contact!.email;
  String get stageLabel {
    if (lead == null) return 'Contact';
    return lead!.isLost ? 'Lost' : lead!.stageName;
  }

  bool get isCompletedLead =>
      lead != null &&
      !lead!.isLost &&
      lead!.stageName.trim().toLowerCase() == 'completed';

  DateTime? get sortDate => lead?.updatedAt ?? lead?.createdAt ?? contact?.createdAt;
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
  _ContactTypeFilter _typeFilter = _ContactTypeFilter.all;
  String _stageFilter = 'all';
  String _salesPersonFilter = 'all';
  int _currentPage = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showLeadContactDetails(CrmLead lead) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.contact_phone_rounded, color: AppTheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                lead.contactName.isNotEmpty ? lead.contactName : lead.name,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            StatusBadge(
              label: lead.isLost ? 'Lost' : lead.stageName,
              color: lead.isLost ? AppTheme.danger : AppTheme.primary,
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _detailRow('Opportunity', lead.name),
                _detailRow(
                  'Contact Name',
                  lead.contactName.isEmpty ? '—' : lead.contactName,
                ),
                _detailRow('Company', lead.company.isEmpty ? '—' : lead.company),
                _detailRow('Phone', lead.phone.isEmpty ? '—' : lead.phone),
                _detailRow('Email', lead.email.isEmpty ? '—' : lead.email),
                _detailRow(
                  'Expected Revenue',
                  AppFormatters.currency(lead.expectedRevenue),
                ),
                if (lead.advanceAmount > 0)
                  _detailRow(
                    'Advance Paid',
                    AppFormatters.currency(lead.advanceAmount),
                  ),
                if (lead.balanceAmount > 0)
                  _detailRow(
                    'Balance Paid',
                    AppFormatters.currency(lead.balanceAmount),
                  ),
                _detailRow(
                  'Sales Person',
                  lead.assignedToName.isEmpty ? '—' : lead.assignedToName,
                ),
                _detailRow(
                  'Ownership',
                  lead.isAssignedByOther
                      ? lead.assignedByDisplay
                      : 'Created by ${lead.createdByName.isNotEmpty ? lead.createdByName : lead.assignedToName}',
                ),
                if (lead.notes.isNotEmpty) _detailRow('Notes', lead.notes),
              ],
            ),
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _stageColor(String stageLabel) {
    switch (stageLabel.trim().toLowerCase()) {
      case 'completed':
      case 'won':
        return AppTheme.success;
      case 'advanced':
      case 'advance':
        return const Color(0xFF0D9488);
      case 'lost':
        return AppTheme.danger;
      case 'contact':
        return AppTheme.textSecondary;
      default:
        return AppTheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final contactsAsync = ref.watch(contactsStreamProvider);
    final leadsAsync = ref.watch(crmLeadsStreamProvider);
    final rawStages =
        ref.watch(crmStagesStreamProvider).value ?? const <CrmStage>[];
    final salesPersons =
        ref.watch(salesPersonsProvider).value ?? const <AppUser>[];

    final allContacts = contactsAsync.value ?? const <ContactRecord>[];
    final allLeads = leadsAsync.value ?? const <CrmLead>[];

    final spStages = rawStages
        .where((s) => !CrmService.isBdmOnlyStageName(s.name))
        .where((s) =>
            _salesPersonFilter == 'all' || s.ownerId == _salesPersonFilter)
        .toList();
    final bdmStages = rawStages
        .where((s) => CrmService.isBdmOnlyStageName(s.name))
        .toList();

    final seenStageKeys = <String>{};
    final stageOptions = <String>[];
    for (final s in [...spStages, ...bdmStages]) {
      final name = s.name.trim();
      if (name.isNotEmpty && seenStageKeys.add(name.toLowerCase())) {
        stageOptions.add(name);
      }
    }
    if (seenStageKeys.add('lost')) {
      stageOptions.add('Lost');
    }

    final effectiveStageFilter =
        _stageFilter == 'all' ||
                stageOptions.any(
                  (s) => s.toLowerCase() == _stageFilter.toLowerCase(),
                )
            ? _stageFilter
            : 'all';

    final items = <_UnifiedContactItem>[
      for (final l in allLeads) _UnifiedContactItem.lead(l),
      for (final c in allContacts) _UnifiedContactItem.manual(c),
    ]..sort((a, b) {
        final ad = a.sortDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = b.sortDate ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });

    final filtered = items.where((item) {
      final q = _search.trim().toLowerCase();
      final l = item.lead;
      final c = item.contact;
      final matchesSearch = q.isEmpty ||
          item.displayName.toLowerCase().contains(q) ||
          item.company.toLowerCase().contains(q) ||
          item.phone.toLowerCase().contains(q) ||
          item.email.toLowerCase().contains(q) ||
          item.subtitle.toLowerCase().contains(q) ||
          (l?.name.toLowerCase().contains(q) ?? false) ||
          (l?.assignedToName.toLowerCase().contains(q) ?? false) ||
          (l?.createdByName.toLowerCase().contains(q) ?? false) ||
          (c?.designation.toLowerCase().contains(q) ?? false);

      final matchesType = switch (_typeFilter) {
        _ContactTypeFilter.all => true,
        _ContactTypeFilter.crmLeads => item.isLead,
        _ContactTypeFilter.completedLeads => item.isCompletedLead,
        _ContactTypeFilter.bdmAssigned => l != null && l.isAssignedByOther,
        _ContactTypeFilter.salesCreated => l != null && !l.isAssignedByOther,
      };

      final matchesStage = effectiveStageFilter == 'all' ||
          (item.isLead &&
              item.stageLabel.trim().toLowerCase() ==
                  effectiveStageFilter.trim().toLowerCase());

      final matchesSalesPerson = _salesPersonFilter == 'all' ||
          (l != null &&
              (l.assignedTo == _salesPersonFilter ||
                  l.createdBy == _salesPersonFilter));

      return matchesSearch &&
          matchesType &&
          matchesStage &&
          matchesSalesPerson;
    }).toList();

    final isLoading =
        (contactsAsync.isLoading && allContacts.isEmpty) ||
            (leadsAsync.isLoading && allLeads.isEmpty);
    final error = contactsAsync.error ?? leadsAsync.error;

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
                  width: 280,
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() {
                      _search = v;
                      _currentPage = 0;
                    }),
                    decoration: InputDecoration(
                      hintText: 'Search name, phone, email, company...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      suffixIcon: _search.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {
                                  _search = '';
                                  _currentPage = 0;
                                });
                              },
                              icon: const Icon(Icons.clear_rounded, size: 18),
                            )
                          : null,
                    ),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<_ContactTypeFilter>(
                    isExpanded: true,
                    initialValue: _typeFilter,
                    decoration: const InputDecoration(labelText: 'Record Type'),
                    items: [
                      for (final f in _ContactTypeFilter.values)
                        DropdownMenuItem(
                          value: f,
                          child: Text(f.label, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        _typeFilter = v;
                        _currentPage = 0;
                      });
                    },
                  ),
                ),
                SizedBox(
                  width: 170,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey(
                      'contact_stage_${_salesPersonFilter}_${stageOptions.join("|")}',
                    ),
                    isExpanded: true,
                    initialValue: effectiveStageFilter,
                    decoration: const InputDecoration(labelText: 'Lead Stage'),
                    items: [
                      const DropdownMenuItem(
                        value: 'all',
                        child: Text('All Stages'),
                      ),
                      for (final st in stageOptions)
                        DropdownMenuItem(
                          value: st,
                          child: Text(st, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        _stageFilter = v;
                        _currentPage = 0;
                      });
                    },
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: salesPersons.any((u) => u.uid == _salesPersonFilter) ||
                            _salesPersonFilter == 'all'
                        ? _salesPersonFilter
                        : 'all',
                    decoration: const InputDecoration(labelText: 'Sales Person'),
                    items: [
                      const DropdownMenuItem(
                        value: 'all',
                        child: Text('All Sales Persons'),
                      ),
                      for (final sp in salesPersons)
                        DropdownMenuItem(
                          value: sp.uid,
                          child: Text(sp.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() {
                        _salesPersonFilter = v;
                        _currentPage = 0;
                      });
                    },
                  ),
                ),
                StatusBadge(
                  label: '${filtered.length} Contacts',
                  color: AppTheme.primary,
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
              child: isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : error != null
                      ? EmptyState(
                          icon: Icons.error_outline_rounded,
                          title: 'Unable to load contacts',
                          message: '$error',
                        )
                      : filtered.isEmpty
                          ? const EmptyState(
                              icon: Icons.contacts_rounded,
                              title: 'No contacts found',
                              message:
                                  'Adjust your search and filter criteria to view leads and contacts.',
                            )
                          : Builder(
                              builder: (context) {
                                final totalPages =
                                    (filtered.length / _rowsPerPage)
                                        .ceil()
                                        .clamp(1, 9999);
                                final safePage =
                                    _currentPage.clamp(0, totalPages - 1);
                                final pageItems = filtered
                                    .skip(safePage * _rowsPerPage)
                                    .take(_rowsPerPage)
                                    .toList();

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: FullWidthTableContainer(
                                        minWidth: 1020,
                                        child: DataTable(
                                              headingRowColor:
                                                  WidgetStateProperty.all(
                                                AppTheme.surfaceSubtle,
                                              ),
                                              columns: const [
                                                DataColumn(label: Text('NAME')),
                                                DataColumn(
                                                  label: Text('COMPANY / SOURCE'),
                                                ),
                                                DataColumn(
                                                  label: Text('STAGE / STATUS'),
                                                ),
                                                DataColumn(
                                                  label: Text('SALES PERSON'),
                                                ),
                                                DataColumn(label: Text('PHONE')),
                                                DataColumn(label: Text('EMAIL')),
                                                DataColumn(
                                                  label: Text('ACTIONS'),
                                                ),
                                              ],
                                              rows: [
                                                for (final item in pageItems)
                                                  DataRow(
                                                    cells: [
                                                      DataCell(
                                                        Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          mainAxisAlignment:
                                                              MainAxisAlignment
                                                                  .center,
                                                          children: [
                                                            Text(
                                                              item.displayName,
                                                              style:
                                                                  const TextStyle(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                            if (item.subtitle
                                                                .isNotEmpty)
                                                              Text(
                                                                item.subtitle,
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize: 11.5,
                                                                  color: AppTheme
                                                                      .textSecondary,
                                                                ),
                                                              ),
                                                          ],
                                                        ),
                                                      ),
                                                      DataCell(
                                                        Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          mainAxisAlignment:
                                                              MainAxisAlignment
                                                                  .center,
                                                          children: [
                                                            Text(
                                                              item.company.isEmpty
                                                                  ? '—'
                                                                  : item.company,
                                                            ),
                                                            Text(
                                                              item.isLead
                                                                  ? 'CRM Lead'
                                                                  : 'Manual Contact',
                                                              style: TextStyle(
                                                                fontSize: 11,
                                                                color: item.isLead
                                                                    ? AppTheme
                                                                        .primary
                                                                    : AppTheme
                                                                        .textMuted,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      DataCell(
                                                        StatusBadge(
                                                          label:
                                                              item.stageLabel,
                                                          color: _stageColor(
                                                            item.stageLabel,
                                                          ),
                                                        ),
                                                      ),
                                                      DataCell(
                                                        item.lead == null
                                                            ? const Text('—')
                                                            : Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                mainAxisAlignment:
                                                                    MainAxisAlignment
                                                                        .center,
                                                                children: [
                                                                  Text(
                                                                    item.lead!
                                                                            .assignedToName
                                                                            .isNotEmpty
                                                                        ? item.lead!.assignedToName
                                                                        : item.lead!.createdByName,
                                                                    style: const TextStyle(
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600,
                                                                    ),
                                                                  ),
                                                                  Text(
                                                                    item.lead!.isAssignedByOther
                                                                        ? item.lead!.assignedByDisplay
                                                                        : 'Created by ${item.lead!.createdByName.isNotEmpty ? item.lead!.createdByName : item.lead!.assignedToName}',
                                                                    style:
                                                                        const TextStyle(
                                                                      fontSize:
                                                                          11,
                                                                      color: AppTheme
                                                                          .textSecondary,
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                      ),
                                                      DataCell(
                                                        Text(
                                                          item.phone.isEmpty
                                                              ? '—'
                                                              : item.phone,
                                                        ),
                                                      ),
                                                      DataCell(
                                                        Text(
                                                          item.email.isEmpty
                                                              ? '—'
                                                              : item.email,
                                                        ),
                                                      ),
                                                      DataCell(
                                                        item.lead != null
                                                            ? IconButton(
                                                                tooltip:
                                                                    'View Lead Contact',
                                                                onPressed: () =>
                                                                    _showLeadContactDetails(
                                                                  item.lead!,
                                                                ),
                                                                icon: const Icon(
                                                                  Icons
                                                                      .visibility_outlined,
                                                                  size: 19,
                                                                ),
                                                              )
                                                            : const Text('—'),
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
