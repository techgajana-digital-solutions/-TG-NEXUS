import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/requirement_document_view.dart';
import 'package:tg_nexus/widgets/table_pagination_bar.dart';

class MediaManagerRequirementsScreen extends ConsumerStatefulWidget {
  const MediaManagerRequirementsScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<MediaManagerRequirementsScreen> createState() =>
      _MediaManagerRequirementsScreenState();
}

class _MediaManagerRequirementsScreenState
    extends ConsumerState<MediaManagerRequirementsScreen> {
  static const int _rowsPerPage = 10;
  final _searchCtrl = TextEditingController();
  String _search = '';
  int _currentPage = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openDetails(RequirementRecord req) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: SizedBox(
          width: 740,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        req.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: RequirementDocumentView(
                    requirement: req,
                    statusLabel: 'Received from BDM',
                    statusColor: AppTheme.success,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reqsAsync = ref.watch(requirementsStreamProvider);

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
                      hintText: 'Search requirement, client, BDM...',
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
                const Chip(
                  avatar: Icon(Icons.visibility_outlined, size: 16),
                  label: Text('Submitted by BDM (View Only)'),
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
              child: reqsAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => EmptyState(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load requirements',
                  message: '$err',
                ),
                data: (reqs) {
                  final filtered = reqs
                      .where((r) => r.targetDepartment == 'media')
                      .where((r) {
                    final q = _search.trim().toLowerCase();
                    return q.isEmpty ||
                        r.title.toLowerCase().contains(q) ||
                        r.clientName.toLowerCase().contains(q) ||
                        r.createdByName.toLowerCase().contains(q);
                  }).toList();

                  if (filtered.isEmpty) {
                    return const EmptyState(
                      icon: Icons.description_outlined,
                      title: 'No media requirements found',
                      message:
                          'Media requirements sent by BDM will appear here.',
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
                              DataColumn(label: Text('REQUIREMENT')),
                              DataColumn(label: Text('CLIENT')),
                              DataColumn(label: Text('ORIGINATING BDM')),
                              DataColumn(label: Text('LINKED PROJECT')),
                              DataColumn(label: Text('SUBMITTED ON')),
                              DataColumn(label: Text('ACTIONS')),
                            ],
                            rows: [
                              for (final r in pageItems)
                                DataRow(
                                  cells: [
                                    DataCell(
                                      InkWell(
                                        onTap: () => _openDetails(r),
                                        child: Text(
                                          r.title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        r.companyName.isNotEmpty
                                            ? '${r.clientName} (${r.companyName})'
                                            : r.clientName,
                                      ),
                                    ),
                                    DataCell(Text(r.createdByName)),
                                    DataCell(
                                      Text(
                                        (r.projectName ?? '').isNotEmpty
                                            ? r.projectName!
                                            : '—',
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        r.createdAt != null
                                            ? AppFormatters.date(r.createdAt!)
                                            : '—',
                                      ),
                                    ),
                                    DataCell(
                                      IconButton(
                                        tooltip: 'View Requirement',
                                        onPressed: () => _openDetails(r),
                                        icon: const Icon(
                                          Icons.visibility_outlined,
                                          size: 19,
                                          color: AppTheme.primary,
                                        ),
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
