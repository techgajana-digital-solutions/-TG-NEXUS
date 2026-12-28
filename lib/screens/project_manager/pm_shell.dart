import 'package:flutter/material.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/screens/project_manager/pm_dashboard_screen.dart';
import 'package:tg_nexus/screens/project_manager/pm_projects_screen.dart';
import 'package:tg_nexus/screens/project_manager/pm_requirements_screen.dart';
import 'package:tg_nexus/screens/project_manager/pm_team_screen.dart';
import 'package:tg_nexus/screens/shared/meetings_screen.dart';
import 'package:tg_nexus/screens/shared/todos_screen.dart';
import 'package:tg_nexus/widgets/role_shell.dart';

class PmShell extends StatefulWidget {
  const PmShell({
    super.key,
    required this.currentUser,
    required this.onSignOut,
  });

  final AppUser currentUser;
  final VoidCallback onSignOut;

  @override
  State<PmShell> createState() => _PmShellState();
}

class _PmShellState extends State<PmShell> {
  String _currentKey = 'dashboard';

  static const _navItems = [
    RoleNavItem(
      key: 'dashboard',
      label: 'Dashboard',
      subtitle: 'Overview of projects, requirements, SRS, and developer modules',
      icon: Icons.dashboard_rounded,
    ),
    RoleNavItem(
      key: 'projects',
      label: 'Project List',
      subtitle: 'Manage projects, modules, developer assignments, and reviews',
      icon: Icons.folder_copy_rounded,
    ),
    RoleNavItem(
      key: 'requirements',
      label: 'Requirement',
      subtitle: 'View incoming BDM requirements and client details',
      icon: Icons.description_rounded,
    ),
    RoleNavItem(
      key: 'our_team',
      label: 'Our Team',
      subtitle: 'View developers in your team, projects, modules, and ratings',
      icon: Icons.groups_rounded,
    ),
    RoleNavItem(
      key: 'meeting',
      label: 'Meeting',
      subtitle: 'Schedule and manage project & team meetings',
      icon: Icons.event_note_rounded,
    ),
    RoleNavItem(
      key: 'todo',
      label: 'To Do List',
      subtitle: 'Track tasks, priorities, due dates, and project links',
      icon: Icons.checklist_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return RoleShell(
      moduleTitle: 'Project Manager Module',
      navItems: _navItems,
      currentKey: _currentKey,
      onSelectKey: (k) => setState(() => _currentKey = k),
      currentUser: widget.currentUser,
      onSignOut: widget.onSignOut,
      child: switch (_currentKey) {
        'dashboard' => PmDashboardScreen(currentUser: widget.currentUser),
        'projects' => PmProjectsScreen(currentUser: widget.currentUser),
        'requirements' => PmRequirementsScreen(currentUser: widget.currentUser),
        'our_team' => PmTeamScreen(currentUser: widget.currentUser),
        'meeting' => MeetingsScreen(currentUser: widget.currentUser),
        'todo' => TodosScreen(currentUser: widget.currentUser),
        _ => PmDashboardScreen(currentUser: widget.currentUser),
      },
    );
  }
}
