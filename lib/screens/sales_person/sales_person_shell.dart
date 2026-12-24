import 'package:flutter/material.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/screens/sales_person/sales_person_dashboard_screen.dart';
import 'package:tg_nexus/screens/shared/crm_screen.dart';
import 'package:tg_nexus/screens/shared/meetings_screen.dart';
import 'package:tg_nexus/screens/shared/todos_screen.dart';
import 'package:tg_nexus/widgets/role_shell.dart';

class SalesPersonShell extends StatefulWidget {
  const SalesPersonShell({
    super.key,
    required this.currentUser,
    required this.onSignOut,
  });

  final AppUser currentUser;
  final VoidCallback onSignOut;

  @override
  State<SalesPersonShell> createState() => _SalesPersonShellState();
}

class _SalesPersonShellState extends State<SalesPersonShell> {
  String _currentKey = 'dashboard';

  static const _navItems = [
    RoleNavItem(
      key: 'dashboard',
      label: 'Dashboard',
      subtitle: 'Sales Person overview and live lead statistics',
      icon: Icons.dashboard_rounded,
    ),
    RoleNavItem(
      key: 'crm',
      label: 'CRM',
      subtitle: 'Manage your assigned and created leads',
      icon: Icons.view_kanban_rounded,
    ),
    RoleNavItem(
      key: 'meeting',
      label: 'Meeting',
      subtitle: 'Schedule and track client & team meetings',
      icon: Icons.event_note_rounded,
    ),
    RoleNavItem(
      key: 'todo',
      label: 'To Do List',
      subtitle: 'Manage your daily tasks, priorities, and due dates',
      icon: Icons.checklist_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return RoleShell(
      moduleTitle: 'Sales Person',
      navItems: _navItems,
      currentKey: _currentKey,
      onSelectKey: (k) => setState(() => _currentKey = k),
      currentUser: widget.currentUser,
      onSignOut: widget.onSignOut,
      child: switch (_currentKey) {
        'dashboard' =>
          SalesPersonDashboardScreen(currentUser: widget.currentUser),
        'crm' => CrmScreen(currentUser: widget.currentUser),
        'meeting' => MeetingsScreen(currentUser: widget.currentUser),
        'todo' => TodosScreen(currentUser: widget.currentUser),
        _ => SalesPersonDashboardScreen(currentUser: widget.currentUser),
      },
    );
  }
}
