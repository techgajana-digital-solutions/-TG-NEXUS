import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/providers/app_providers.dart';
import 'package:tg_nexus/widgets/empty_state.dart';
import 'package:tg_nexus/widgets/full_width_table.dart';
import 'package:tg_nexus/widgets/stat_card.dart';
import 'package:tg_nexus/widgets/status_badge.dart';

class AdminDeveloperListScreen extends ConsumerStatefulWidget {
  const AdminDeveloperListScreen({
    super.key,
    this.initialDeveloperId,
  });

  final String? initialDeveloperId;

  @override
  ConsumerState<AdminDeveloperListScreen> createState() =>
      _AdminDeveloperListScreenState();
}

class _AdminDeveloperListScreenState
    extends ConsumerState<AdminDeveloperListScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  String? _selectedDevId;

  @override
  void initState() {
    super.initState();
    _selectedDevId = widget.initialDeveloperId;
  }

  @override
  void didUpdateWidget(covariant AdminDeveloperListScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDeveloperId != null &&
        widget.initialDeveloperId != oldWidget.initialDeveloperId) {
      _selectedDevId = widget.initialDeveloperId;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final devsAsync = ref.watch(developersProvider);
    final modules = ref.watch(projectModulesStreamProvider).value ??
        const <ProjectModuleRecord>[];
    final projects =
        ref.watch(projectsStreamProvider).value ?? const <ProjectRecord>[];

    return devsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load developers',
        message: '$err',
      ),
      data: (developers) {
        final selectedDev = _selectedDevId == null
            ? null
            : developers
                .where((d) => d.uid == _selectedDevId)
                .cast<AppUser?>()
                .firstOrNull;

        if (selectedDev != null) {
          return _DeveloperDetailView(
            developer: selectedDev,
            modules: modules
                .where((m) => m.assignedDeveloperId == selectedDev.uid)
                .toList(),
            projects: projects,
            onBack: () => setState(() => _selectedDevId = null),
          );
        }

        final filtered = developers.where((d) {
          final q = _search.trim().toLowerCase();
          return q.isEmpty ||
              d.name.toLowerCase().contains(q) ||
              d.email.toLowerCase().contains(q) ||
              d.designation.toLowerCase().contains(q);
        }).toList();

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
                        onChanged: (v) => setState(() => _search = v),
                        decoration: InputDecoration(
                          hintText: 'Search developer name, email...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 19),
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
                    Text(
                      '${filtered.length} Developer${filtered.length == 1 ? '' : 's'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textSecondary,
                      ),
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
                      ? const EmptyState(
                          icon: Icons.code_off_rounded,
                          title: 'No developers found',
                          message:
                              'Active Developer accounts will appear here with their project & rating history.',
                        )
                      : FullWidthTableContainer(
                          minWidth: 920,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              AppTheme.surfaceSubtle,
                            ),
                            columns: const [
                              DataColumn(label: Text('DEVELOPER')),
                              DataColumn(label: Text('EMAIL')),
                              DataColumn(label: Text('PROJECTS')),
                              DataColumn(label: Text('MODULES')),
                              DataColumn(label: Text('AVG RATING')),
                              DataColumn(label: Text('ACTIONS')),
                            ],
                            rows: [
                              for (final d in filtered)
                                _buildDeveloperRow(d, modules),
                            ],
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  DataRow _buildDeveloperRow(
    AppUser dev,
    List<ProjectModuleRecord> allModules,
  ) {
    final devMods =
        allModules.where((m) => m.assignedDeveloperId == dev.uid).toList();
    final projectCount = devMods.map((m) => m.projectId).toSet().length;
    final completedCount =
        devMods.where((m) => m.status == ProjectModuleStatus.approved).length;
    final rated = devMods.where((m) => m.developerRating != null).toList();
    final avgRating = rated.isEmpty
        ? null
        : rated.fold<int>(0, (s, m) => s + m.developerRating!) / rated.length;

    return DataRow(
      cells: [
        DataCell(
          InkWell(
            onTap: () => setState(() => _selectedDevId = dev.uid),
            child: Text(
              dev.name,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ),
        ),
        DataCell(Text(dev.email)),
        DataCell(Text('$projectCount')),
        DataCell(Text('$completedCount/${devMods.length} completed')),
        DataCell(
          avgRating == null
              ? const Text(
                  'Not rated',
                  style: TextStyle(color: AppTheme.textMuted),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: Color(0xFFF59E0B),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${avgRating.toStringAsFixed(1)} / 5 (${rated.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
        ),
        DataCell(
          OutlinedButton.icon(
            onPressed: () => setState(() => _selectedDevId = dev.uid),
            icon: const Icon(Icons.visibility_outlined, size: 16),
            label: const Text('Explore'),
          ),
        ),
      ],
    );
  }
}

class _DeveloperDetailView extends StatelessWidget {
  const _DeveloperDetailView({
    required this.developer,
    required this.modules,
    required this.projects,
    required this.onBack,
  });

  final AppUser developer;
  final List<ProjectModuleRecord> modules;
  final List<ProjectRecord> projects;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final projectIds = modules.map((m) => m.projectId).toSet();
    final rated = modules.where((m) => m.developerRating != null).toList();
    final avgRating = rated.isEmpty
        ? null
        : rated.fold<int>(0, (s, m) => s + m.developerRating!) / rated.length;
    final completedCount =
        modules.where((m) => m.status == ProjectModuleStatus.approved).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTheme.pagePadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.cardShadow,
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Back to Developer List',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  radius: 24,
                  backgroundColor:
                      developer.role.color.withValues(alpha: 0.14),
                  child: Text(
                    developer.name.isNotEmpty
                        ? developer.name[0].toUpperCase()
                        : 'D',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: developer.role.color,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        developer.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${developer.email}'
                        '${developer.phone.isNotEmpty ? ' • ${developer.phone}' : ''}'
                        '${developer.designation.isNotEmpty ? ' • ${developer.designation}' : ''}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      if (developer.bio.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Skills: ${developer.bio}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 20,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          avgRating != null
                              ? '${avgRating.toStringAsFixed(1)} / 5'
                              : 'No ratings yet',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFB45309),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${projectIds.length} Projects • $completedCount/${modules.length} Modules Completed',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Three KPI Summary Cards
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 820 ? 3 : 1;
              const spacing = 14.0;
              final cardWidth =
                  (constraints.maxWidth - (cols - 1) * spacing) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Projects Worked On',
                      value: '${projectIds.length}',
                      icon: Icons.folder_copy_rounded,
                      accentColor: AppTheme.primary,
                      subtitle: projectIds.isEmpty
                          ? 'No projects assigned yet'
                          : 'Across assigned project modules',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Modules Worked On',
                      value: '${modules.length}',
                      icon: Icons.code_rounded,
                      accentColor: const Color(0xFF7C3AED),
                      subtitle:
                          '$completedCount completed • ${modules.length - completedCount} pending',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Overall Star Rating',
                      value: avgRating != null
                          ? '${avgRating.toStringAsFixed(1)} / 5 ★'
                          : 'Not rated',
                      icon: Icons.star_rounded,
                      accentColor: const Color(0xFFF59E0B),
                      subtitle: rated.isEmpty
                          ? 'No rated modules yet'
                          : 'Based on ${rated.length} rated module${rated.length == 1 ? '' : 's'}',
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(AppTheme.cardRadius),
              border: Border.all(color: AppTheme.border),
              boxShadow: AppTheme.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Projects & Modules Worked On (${modules.length})',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Divider(),
                if (modules.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: EmptyState(
                      icon: Icons.code_off_rounded,
                      title: 'No modules assigned yet',
                      message:
                          'Modules assigned to this developer will appear here.',
                    ),
                  )
                else
                  for (final m in modules)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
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
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.title,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'Project: ${m.projectName} • Client: ${m.clientName}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              StatusBadge(
                                label: m.displayStatusLabel,
                                color: m.displayStatusColor,
                              ),
                              if (m.developerRating != null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        size: 15,
                                        color: Color(0xFFF59E0B),
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        '${m.developerRating}/5',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFB45309),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Progress: ${m.progressPercent}%'
                            '${m.deadline != null ? ' • Deadline: ${AppFormatters.date(m.deadline!)}' : ''}'
                            '${m.approvedByName.isNotEmpty ? ' • Approved by ${m.approvedByName}' : ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          if (m.effectiveApprovalNotes.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'PM Approval Note: ${m.effectiveApprovalNotes}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.success,
                              ),
                            ),
                          ],
                          if (m.requirementPoints.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            for (var idx = 0;
                                idx < m.requirementPoints.length;
                                idx++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 3),
                                child: Text(
                                  '${idx + 1}. ${m.requirementPoints[idx]}',
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
