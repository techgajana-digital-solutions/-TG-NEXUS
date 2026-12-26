import 'package:flutter/material.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/screens/developer/developer_dashboard_screen.dart';
import 'package:tg_nexus/screens/developer/developer_profile_screen.dart';
import 'package:tg_nexus/screens/developer/developer_projects_screen.dart';
import 'package:tg_nexus/screens/shared/meetings_screen.dart';
import 'package:tg_nexus/screens/shared/todos_screen.dart';
import 'package:tg_nexus/widgets/role_shell.dart';

class DeveloperShell extends StatefulWidget {
  const DeveloperShell({
    super.key,
    required this.currentUser,
    required this.onSignOut,
  });

  final AppUser currentUser;
  final VoidCallback onSignOut;

  @override
  State<DeveloperShell> createState() => _DeveloperShellState();
}

class _DeveloperShellState extends State<DeveloperShell> {
  String _currentKey = 'dashboard';

  static const _navItems = [
    RoleNavItem(
      key: 'dashboard',
      label: 'Dashboard',
      subtitle: 'Overview of assigned modules, corrections, meetings, and tasks',
      icon: Icons.dashboard_rounded,
    ),
    RoleNavItem(
      key: 'my_projects',
      label: 'My Projects',
      subtitle: 'Work on assigned project modules, submit work, and handle corrections',
      icon: Icons.code_rounded,
    ),
    RoleNavItem(
      key: 'profile',
      label: 'My Profile',
      subtitle: 'View account details and update permitted personal profile fields',
      icon: Icons.person_outline_rounded,
    ),
    RoleNavItem(
      key: 'meeting',
      label: 'Meeting',
      subtitle: 'View project meetings and manage your scheduled meetings',
      icon: Icons.event_note_rounded,
    ),
    RoleNavItem(
      key: 'todo',
      label: 'To Do List',
      subtitle: 'Manage tasks linked to your assigned projects and modules',
      icon: Icons.checklist_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return RoleShell(
      moduleTitle: 'Developer Module',
      navItems: _navItems,
      currentKey: _currentKey,
      onSelectKey: (k) => setState(() => _currentKey = k),
      currentUser: widget.currentUser,
      onSignOut: widget.onSignOut,
      child: switch (_currentKey) {
        'dashboard' =>
          DeveloperDashboardScreen(currentUser: widget.currentUser),
        'my_projects' =>
          DeveloperProjectsScreen(currentUser: widget.currentUser),
        'profile' => DeveloperProfileScreen(currentUser: widget.currentUser),
        'meeting' => MeetingsScreen(currentUser: widget.currentUser),
        'todo' => TodosScreen(currentUser: widget.currentUser),
        _ => DeveloperDashboardScreen(currentUser: widget.currentUser),
      },
    );
  }
}
