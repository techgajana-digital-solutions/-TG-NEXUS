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

class MediaManagerTeamScreen extends ConsumerStatefulWidget {
  const MediaManagerTeamScreen({super.key, required this.currentUser});

  final AppUser currentUser;

  @override
  ConsumerState<MediaManagerTeamScreen> createState() =>
      _MediaManagerTeamScreenState();
}

class _MediaManagerTeamScreenState
    extends ConsumerState<MediaManagerTeamScreen> {
  final _searchCtrl = TextEditingController();
  String _search = '';
  String? _selectedMemberId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final membersAsync = ref.watch(mediaTeamMembersProvider);
    final modules = ref.watch(mediaModulesStreamProvider).value ??
        const <ProjectModuleRecord>[];

    return membersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => EmptyState(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load your team',
        message: '$err',
      ),
      data: (allMembers) {
        final myTeam = allMembers
            .where((m) => m.managerId == widget.currentUser.uid)
            .toList();

        final selectedMember = _selectedMemberId == null
            ? null
            : myTeam
                .where((m) => m.uid == _selectedMemberId)
                .cast<AppUser?>()
                .firstOrNull;

        if (selectedMember != null) {
          return _MediaTeamMemberDetail(
            member: selectedMember,
            modules: modules
                .where((m) => m.assignedDeveloperId == selectedMember.uid)
                .toList(),
            onBack: () => setState(() => _selectedMemberId = null),
          );
        }

        final filtered = myTeam.where((m) {
          final q = _search.trim().toLowerCase();
          return q.isEmpty ||
              m.name.toLowerCase().contains(q) ||
              m.email.toLowerCase().contains(q) ||
              m.phone.toLowerCase().contains(q);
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
                          hintText: 'Search team member, email, phone...',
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
                      '${filtered.length} Team Member${filtered.length == 1 ? '' : 's'}',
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
                          icon: Icons.groups_outlined,
                          title: 'No media members in your team yet',
                          message:
                              'Media Team Members assigned to you by Admin will appear here.',
                        )
                      : FullWidthTableContainer(
                          minWidth: 940,
                          child: DataTable(
                            headingRowColor: WidgetStateProperty.all(
                              AppTheme.surfaceSubtle,
                            ),
                            columns: const [
                              DataColumn(label: Text('MEDIA MEMBER')),
                              DataColumn(label: Text('EMAIL')),
                              DataColumn(label: Text('PHONE')),
                              DataColumn(label: Text('PROJECTS')),
                              DataColumn(label: Text('MODULES')),
                              DataColumn(label: Text('AVG RATING')),
                              DataColumn(label: Text('ACTIONS')),
                            ],
                            rows: [
                              for (final m in filtered) _buildRow(m, modules),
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

  DataRow _buildRow(AppUser member, List<ProjectModuleRecord> allModules) {
    final memberMods =
        allModules.where((m) => m.assignedDeveloperId == member.uid).toList();
    final projectCount = memberMods.map((m) => m.projectId).toSet().length;
    final completedCount =
        memberMods.where((m) => m.status == ProjectModuleStatus.approved).length;
    final rated = memberMods.where((m) => m.developerRating != null).toList();
    final avgRating = rated.isEmpty
        ? null
        : rated.fold<int>(0, (s, m) => s + m.developerRating!) / rated.length;

    return DataRow(
      cells: [
        DataCell(
          InkWell(
            onTap: () => setState(() => _selectedMemberId = member.uid),
            child: Text(
              member.name,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ),
        ),
        DataCell(Text(member.email)),
        DataCell(Text(member.phone.isEmpty ? '—' : member.phone)),
        DataCell(Text('$projectCount')),
        DataCell(Text('$completedCount/${memberMods.length} completed')),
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
            onPressed: () => setState(() => _selectedMemberId = member.uid),
            icon: const Icon(Icons.explore_outlined, size: 16),
            label: const Text('Explore'),
          ),
        ),
      ],
    );
  }
}

class _MediaTeamMemberDetail extends StatelessWidget {
  const _MediaTeamMemberDetail({
    required this.member,
    required this.modules,
    required this.onBack,
  });

  final AppUser member;
  final List<ProjectModuleRecord> modules;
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
                  tooltip: 'Back to Our Team',
                  onPressed: onBack,
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 8),
                CircleAvatar(
                  radius: 24,
                  backgroundColor: member.role.color.withValues(alpha: 0.14),
                  child: Text(
                    member.name.isNotEmpty
                        ? member.name[0].toUpperCase()
                        : 'M',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: member.role.color,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        member.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${member.email}'
                        '${member.phone.isNotEmpty ? ' • ${member.phone}' : ''}'
                        '${member.designation.isNotEmpty ? ' • ${member.designation}' : ''}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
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
                      subtitle: 'Across assigned media modules',
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: StatCard(
                      title: 'Modules Worked On',
                      value: '${modules.length}',
                      icon: Icons.perm_media_rounded,
                      accentColor: const Color(0xFFDB2777),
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
                  'Projects & Modules (${modules.length})',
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
                      icon: Icons.perm_media_outlined,
                      title: 'No modules assigned yet',
                      message:
                          'Modules assigned to this media team member will appear here.',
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
                            '${m.deadline != null ? ' • Deadline: ${AppFormatters.date(m.deadline!)}' : ''}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          if (m.effectiveApprovalNotes.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Manager Approval Note: ${m.effectiveApprovalNotes}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.success,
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

