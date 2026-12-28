import 'package:flutter/material.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/screens/bdm/bdm_dashboard_screen.dart';
import 'package:tg_nexus/screens/bdm/contacts_screen.dart';
import 'package:tg_nexus/screens/bdm/invoices_screen.dart';
import 'package:tg_nexus/screens/bdm/projects_screen.dart';
import 'package:tg_nexus/screens/bdm/quotations_screen.dart';
import 'package:tg_nexus/screens/bdm/requirements_screen.dart';
import 'package:tg_nexus/screens/shared/crm_screen.dart';
import 'package:tg_nexus/screens/shared/meetings_screen.dart';
import 'package:tg_nexus/screens/shared/todos_screen.dart';
import 'package:tg_nexus/widgets/role_shell.dart';

class BdmShell extends StatefulWidget {
  const BdmShell({
    super.key,
    required this.currentUser,
    required this.onSignOut,
  });

  final AppUser currentUser;
  final VoidCallback onSignOut;

  @override
  State<BdmShell> createState() => _BdmShellState();
}

class _BdmShellState extends State<BdmShell> {
  String _currentKey = 'dashboard';

  static const _navItems = [
    RoleNavItem(
      key: 'dashboard',
      label: 'Dashboard',
      subtitle: 'BDM overview across leads, requirements, projects, and billing',
      icon: Icons.dashboard_rounded,
    ),
    RoleNavItem(
      key: 'crm',
      label: 'CRM',
      subtitle: 'Manage all Sales Person leads, assignments, and pipeline',
      icon: Icons.view_kanban_rounded,
    ),
    RoleNavItem(
      key: 'invoice',
      label: 'Invoice',
      subtitle: 'Create, manage, and export client invoices as PDF',
      icon: Icons.receipt_long_rounded,
    ),
    RoleNavItem(
      key: 'quotation',
      label: 'Quotation',
      subtitle: 'Create, manage, and export client quotations as PDF',
      icon: Icons.request_quote_rounded,
    ),
    RoleNavItem(
      key: 'projects',
      label: 'PM Project List',
      subtitle: 'Track Project Manager projects and module progress',
      icon: Icons.folder_copy_rounded,
    ),
    RoleNavItem(
      key: 'media_projects',
      label: 'Media Project List',
      subtitle: 'Track Media Manager projects, deliverables, and module progress',
      icon: Icons.perm_media_rounded,
    ),
    RoleNavItem(
      key: 'requirements',
      label: 'PM Requirement',
      subtitle: 'Submit project requirements to Project Manager',
      icon: Icons.description_rounded,
    ),
    RoleNavItem(
      key: 'media_requirements',
      label: 'Media Requirement',
      subtitle: 'Submit media requirements to Media Manager',
      icon: Icons.video_file_rounded,
    ),
    RoleNavItem(
      key: 'meeting',
      label: 'Meeting',
      subtitle: 'Schedule and track client & internal meetings',
      icon: Icons.event_note_rounded,
    ),
    RoleNavItem(
      key: 'todo',
      label: 'To Do List',
      subtitle: 'Track tasks, priorities, and due dates',
      icon: Icons.checklist_rounded,
    ),
    RoleNavItem(
      key: 'contact',
      label: 'Contact',
      subtitle: 'Manage business and client directory',
      icon: Icons.contacts_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return RoleShell(
      moduleTitle: 'BDM Module',
      navItems: _navItems,
      currentKey: _currentKey,
      onSelectKey: (k) => setState(() => _currentKey = k),
      currentUser: widget.currentUser,
      onSignOut: widget.onSignOut,
      child: switch (_currentKey) {
        'dashboard' => BdmDashboardScreen(currentUser: widget.currentUser),
        'crm' => CrmScreen(currentUser: widget.currentUser),
        'invoice' => InvoicesScreen(currentUser: widget.currentUser),
        'quotation' => QuotationsScreen(currentUser: widget.currentUser),
        'projects' => ProjectsScreen(currentUser: widget.currentUser),
        'media_projects' => ProjectsScreen(
            currentUser: widget.currentUser,
            isMedia: true,
          ),
        'requirements' => RequirementsScreen(currentUser: widget.currentUser),
        'media_requirements' => RequirementsScreen(
            currentUser: widget.currentUser,
            isMedia: true,
          ),
        'meeting' => MeetingsScreen(currentUser: widget.currentUser),
        'todo' => TodosScreen(currentUser: widget.currentUser),
        'contact' => ContactsScreen(currentUser: widget.currentUser),
        _ => BdmDashboardScreen(currentUser: widget.currentUser),
      },
    );
  }
}
