import 'package:flutter/material.dart';
import 'package:tg_nexus/core/theme/app_theme.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/widgets/notifications_panel.dart';
import 'package:tg_nexus/widgets/tg_logo.dart';

class RoleNavItem {
  const RoleNavItem({
    required this.key,
    required this.label,
    required this.subtitle,
    required this.icon,
  });

  final String key;
  final String label;
  final String subtitle;
  final IconData icon;
}

class RoleShell extends StatefulWidget {
  const RoleShell({
    super.key,
    required this.moduleTitle,
    required this.navItems,
    required this.currentKey,
    required this.onSelectKey,
    required this.currentUser,
    required this.onSignOut,
    required this.child,
  });

  final String moduleTitle;
  final List<RoleNavItem> navItems;
  final String currentKey;
  final ValueChanged<String> onSelectKey;
  final AppUser currentUser;
  final VoidCallback onSignOut;
  final Widget child;

  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  bool _manualCollapsed = false;

  RoleNavItem get _currentItem => widget.navItems.firstWhere(
        (i) => i.key == widget.currentKey,
        orElse: () => widget.navItems.first,
      );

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
                        Padding(
                          padding: const EdgeInsets.only(left: 12, bottom: 10),
                          child: Text(
                            widget.moduleTitle.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      for (final item in widget.navItems)
                        SafeNotificationsBuilder(
                          builder: (ctx, summary) {
                            final rawCount =
                                summary.badgeCounts[item.key] ?? 0;
                            final count =
                                item.key == widget.currentKey ? 0 : rawCount;
                            return _RoleSidebarItem(
                              item: item,
                              selected: item.key == widget.currentKey,
                              compact: compact,
                              unreadCount: count,
                              onTap: () {
                                markSectionSeenSafely(
                                  ctx,
                                  widget.currentUser.uid,
                                  item.key,
                                );
                                widget.onSelectKey(item.key);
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
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'TG NEXUS',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                      letterSpacing: 0.4,
                    ),
                  ),
                  Text(
                    widget.currentUser.role.label,
                    style: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 11.5,
                    ),
                    overflow: TextOverflow.ellipsis,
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
    final item = _currentItem;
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
                  item.label,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                Text(
                  item.subtitle,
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
              if (widget.navItems.any((i) => i.key == key)) {
                widget.onSelectKey(key);
              }
            },
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: widget.currentUser.role.color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: widget.currentUser.role.color.withValues(alpha: 0.25),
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
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: widget.currentUser.role.color,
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
                    backgroundColor: widget.currentUser.role.color,
                    child: Text(
                      widget.currentUser.name.isNotEmpty
                          ? widget.currentUser.name[0].toUpperCase()
                          : 'U',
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

class _RoleSidebarItem extends StatelessWidget {
  const _RoleSidebarItem({
    required this.item,
    required this.selected,
    required this.compact,
    this.unreadCount = 0,
    required this.onTap,
  });

  final RoleNavItem item;
  final bool selected;
  final bool compact;
  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Tooltip(
        message: compact ? item.label : '',
        child: Material(
          color: selected ? AppTheme.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            hoverColor: AppTheme.sidebarHover,
            onTap: onTap,
            child: Container(
              height: 42,
              padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 14),
              child: Row(
                mainAxisAlignment:
                    compact ? MainAxisAlignment.center : MainAxisAlignment.start,
                children: [
                  Icon(
                    item.icon,
                    size: 19,
                    color: selected ? Colors.white : const Color(0xFF94A3B8),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.label,
                        style: TextStyle(
                          color:
                              selected ? Colors.white : const Color(0xFFCBD5E1),
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          fontSize: 13.5,
                        ),
                        overflow: TextOverflow.ellipsis,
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
