import 'package:flutter/material.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/screens/media_member/media_member_dashboard_screen.dart';
import 'package:tg_nexus/screens/media_member/media_member_profile_screen.dart';
import 'package:tg_nexus/screens/media_member/media_member_projects_screen.dart';
import 'package:tg_nexus/screens/shared/meetings_screen.dart';
import 'package:tg_nexus/screens/shared/todos_screen.dart';
import 'package:tg_nexus/widgets/role_shell.dart';

class MediaMemberShell extends StatefulWidget {
  const MediaMemberShell({
    super.key,
    required this.currentUser,
    required this.onSignOut,
  });

  final AppUser currentUser;
  final VoidCallback onSignOut;

  @override
  State<MediaMemberShell> createState() => _MediaMemberShellState();
}

class _MediaMemberShellState extends State<MediaMemberShell> {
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
      subtitle:
          'Work on assigned media modules, submit work, and handle corrections',
      icon: Icons.perm_media_rounded,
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
      subtitle: 'View media meetings and manage your scheduled meetings',
      icon: Icons.event_note_rounded,
    ),
    RoleNavItem(
      key: 'todo',
      label: 'To Do List',
      subtitle: 'Manage tasks linked to your assigned media projects and modules',
      icon: Icons.checklist_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return RoleShell(
      moduleTitle: 'Media Member Module',
      navItems: _navItems,
      currentKey: _currentKey,
      onSelectKey: (k) => setState(() => _currentKey = k),
      currentUser: widget.currentUser,
      onSignOut: widget.onSignOut,
      child: switch (_currentKey) {
        'dashboard' =>
          MediaMemberDashboardScreen(currentUser: widget.currentUser),
        'my_projects' =>
          MediaMemberProjectsScreen(currentUser: widget.currentUser),
        'profile' =>
          MediaMemberProfileScreen(currentUser: widget.currentUser),
        'meeting' => MeetingsScreen(currentUser: widget.currentUser),
        'todo' => TodosScreen(currentUser: widget.currentUser),
        _ => MediaMemberDashboardScreen(currentUser: widget.currentUser),
      },
    );
  }
}

