import 'package:flutter/material.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/widgets/notifications_panel.dart';
import 'package:tg_nexus/widgets/tg_logo.dart';

enum AdminSection {
  dashboard(
    'Dashboard',
    'System overview, user distribution, and expense analytics',
    Icons.dashboard_rounded,
  ),
  users(
    'Users',
    'Manage accounts, roles, status, and password setup across 7 roles',
    Icons.group_rounded,
  ),
  myExpense(
    'My Expense',
    'Track, filter, and manage Admin operational expenses',
    Icons.receipt_long_rounded,
  ),
  salesPersonsCrm(
    'Sales Persons CRM',
    'Read-only view of all Sales Person CRM pipelines and leads',
    Icons.view_kanban_outlined,
  ),
  bdmCrm(
    'BDM CRM',
    'Read-only view of BDM CRM stages, payments, and lead progress',
    Icons.business_center_outlined,
  ),
  quotations(
    'Quotations',
    'Review, accept, or reject quotations sent by BDM',
    Icons.request_quote_rounded,
  ),
  invoices(
    'Invoices',
    'Read-only view of invoices created by BDM',
    Icons.receipt_outlined,
  ),
  projects(
    'PM Project List',
    'Read-only view of Project Manager projects and module progress',
    Icons.folder_copy_rounded,
  ),
  mediaProjects(
    'Media Project List',
    'Read-only view of media projects and module progress',
    Icons.perm_media_rounded,
  ),
  developers(
    'Developer List',
    'View developers, assigned projects, modules, and ratings',
    Icons.code_rounded,
  ),
  toDoList(
    'To Do List',
    'Manage personal tasks, priorities, due dates, and completion status',
    Icons.checklist_rounded,
  ),
  meetings(
    'Meeting',
    'View team meetings and join scheduled meeting links',
    Icons.video_call_rounded,
  );

  const AdminSection(this.label, this.subtitle, this.icon);
  final String label;
  final String subtitle;
  final IconData icon;
}

class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.currentSection,
    required this.onSelectSection,
    required this.currentUser,
    required this.onSignOut,
    required this.child,
  });

  final AdminSection currentSection;
  final ValueChanged<AdminSection> onSelectSection;
  final AppUser currentUser;
  final VoidCallback onSignOut;
  final Widget child;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  bool _manualCollapsed = false;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final compact = _manualCollapsed || width < 960;

    return Scaffold(
      body: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: compact ? 78 : 252,
            decoration: const BoxDecoration(
              color: AppTheme.sidebarBg,
              border: Border(right: BorderSide(color: Color(0xFF1E293B))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildBrandHeader(compact),
                const Divider(color: Color(0xFF1E293B), height: 1),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      if (!compact)
                        const Padding(
                          padding: EdgeInsets.only(left: 12, bottom: 10),
                          child: Text(
                            'ADMIN MODULE',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      for (final section in AdminSection.values)
                        SafeNotificationsBuilder(
                          builder: (ctx, summary) {
                            final rawCount =
                                summary.badgeCounts[section.name] ?? 0;
                            final count =
                                section == widget.currentSection ? 0 : rawCount;
                            return _SidebarItem(
                              section: section,
                              selected: section == widget.currentSection,
                              compact: compact,
                              unreadCount: count,
                              onTap: () {
                                markSectionSeenSafely(
                                  ctx,
                                  widget.currentUser.uid,
                                  section.name,
                                );
                                widget.onSelectSection(section);
                              },
                            );
                          },
                        ),
                    ],
                  ),
                ),
                const Divider(color: Color(0xFF1E293B), height: 1),
                _buildUserFooter(compact),
              ],
            ),
          ),
          Expanded(
            child: Column(
              children: [
                _buildTopBar(width >= 960),
                Expanded(child: widget.child),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandHeader(bool compact) {
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 18,
        vertical: 18,
      ),
      child: Row(
        mainAxisAlignment:
            compact ? MainAxisAlignment.center : MainAxisAlignment.start,
        children: [
          const TgLogo(size: 38, borderRadius: 10),
          if (!compact) ...[
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TG NEXUS',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                      letterSpacing: 0.4,
                    ),
                  ),
                  Text(
                    'Enterprise Admin',
                    style: TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopBar(bool canToggleSidebar) {
    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Row(
        children: [
          if (canToggleSidebar) ...[
            IconButton(
              tooltip: _manualCollapsed ? 'Expand Sidebar' : 'Collapse Sidebar',
              onPressed: () =>
                  setState(() => _manualCollapsed = !_manualCollapsed),
              icon: Icon(
                _manualCollapsed
                    ? Icons.menu_open_rounded
                    : Icons.menu_rounded,
                color: AppTheme.textSecondary,
                size: 20,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.currentSection.label,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                Text(
                  widget.currentSection.subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          NotificationBellButton(
            currentUser: widget.currentUser,
            onNavigateSection: (key) {
              for (final s in AdminSection.values) {
                if (s.name == key) {
                  widget.onSelectSection(s);
                  break;
                }
              }
            },
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.primaryLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppTheme.primary.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppTheme.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  widget.currentUser.role.label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUserFooter(bool compact) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: compact
          ? IconButton(
              tooltip: 'Sign Out',
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout_rounded, color: Color(0xFF94A3B8)),
            )
          : Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.sidebarHover,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: AppTheme.primary,
                    child: Text(
                      widget.currentUser.name.isNotEmpty
                          ? widget.currentUser.name[0].toUpperCase()
                          : 'A',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.currentUser.name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          widget.currentUser.email,
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 11,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sign Out',
                    onPressed: widget.onSignOut,
                    icon: const Icon(
                      Icons.logout_rounded,
                      color: Color(0xFF94A3B8),
                      size: 19,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.section,
    required this.selected,
    required this.compact,
    this.unreadCount = 0,
    required this.onTap,
  });

  final AdminSection section;
  final bool selected;
  final bool compact;
  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Tooltip(
        message: compact ? section.label : '',
        child: Material(
          color: selected ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            hoverColor: AppTheme.sidebarHover,
            onTap: onTap,
            child: Container(
              height: 44,
              padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 14),
              child: Row(
                mainAxisAlignment:
                    compact ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  Icon(
                    section.icon,
                    size: 20,
                    color: selected ? Colors.white : const Color(0xFF94A3B8),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        section.label,
                        style: TextStyle(
                          color:
                              selected ? Colors.white : const Color(0xFFCBD5E1),
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    SidebarUnreadBadge(count: unreadCount),
                  ] else if (unreadCount > 0) ...[
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.only(left: 2),
                      decoration: const BoxDecoration(
                        color: AppTheme.danger,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
