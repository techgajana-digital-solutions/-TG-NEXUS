import 'package:flutter/material.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/screens/media_manager/media_manager_dashboard_screen.dart';
import 'package:tg_nexus/screens/media_manager/media_manager_projects_screen.dart';
import 'package:tg_nexus/screens/media_manager/media_manager_requirements_screen.dart';
import 'package:tg_nexus/screens/media_manager/media_manager_team_screen.dart';
import 'package:tg_nexus/screens/shared/meetings_screen.dart';
import 'package:tg_nexus/screens/shared/todos_screen.dart';
import 'package:tg_nexus/widgets/role_shell.dart';

class MediaManagerShell extends StatefulWidget {
  const MediaManagerShell({
    super.key,
    required this.currentUser,
    required this.onSignOut,
  });

  final AppUser currentUser;
  final VoidCallback onSignOut;

  @override
  State<MediaManagerShell> createState() => _MediaManagerShellState();
}

class _MediaManagerShellState extends State<MediaManagerShell> {
  String _currentKey = 'dashboard';

  static const _navItems = [
    RoleNavItem(
      key: 'dashboard',
      label: 'Dashboard',
      subtitle: 'Overview of media projects, requirements, and team modules',
      icon: Icons.dashboard_rounded,
    ),
    RoleNavItem(
      key: 'projects',
      label: 'Project List',
      subtitle:
          'Manage media projects, modules, team assignments, and reviews',
      icon: Icons.folder_copy_rounded,
    ),
    RoleNavItem(
      key: 'requirements',
      label: 'Requirement',
      subtitle: 'View incoming BDM media requirements and client details',
      icon: Icons.description_rounded,
    ),
    RoleNavItem(
      key: 'our_team',
      label: 'Our Team',
      subtitle:
          'View media team members in your team, projects, modules, and ratings',
      icon: Icons.groups_rounded,
    ),
    RoleNavItem(
      key: 'meeting',
      label: 'Meeting',
      subtitle: 'Schedule and manage media project & team meetings',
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
      moduleTitle: 'Media Manager Module',
      navItems: _navItems,
      currentKey: _currentKey,
      onSelectKey: (k) => setState(() => _currentKey = k),
      currentUser: widget.currentUser,
      onSignOut: widget.onSignOut,
      child: switch (_currentKey) {
        'dashboard' =>
          MediaManagerDashboardScreen(currentUser: widget.currentUser),
        'projects' =>
          MediaManagerProjectsScreen(currentUser: widget.currentUser),
        'requirements' =>
          MediaManagerRequirementsScreen(currentUser: widget.currentUser),
        'our_team' => MediaManagerTeamScreen(currentUser: widget.currentUser),
        'meeting' => MeetingsScreen(currentUser: widget.currentUser),
        'todo' => TodosScreen(currentUser: widget.currentUser),
        _ => MediaManagerDashboardScreen(currentUser: widget.currentUser),
      },
    );
  }
}
