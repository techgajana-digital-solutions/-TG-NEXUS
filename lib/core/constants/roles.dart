import 'package:flutter/material.dart';

/// All 7 TG NEXUS roles defined in SRF Version 1.0.
enum UserRole {
  admin('admin', 'Admin', Color(0xFF4F46E5)),
  salesPerson('sales_person', 'Sales Person', Color(0xFF0284C7)),
  bdm('bdm', 'BDM', Color(0xFF0D9488)),
  projectManager('project_manager', 'Project Manager', Color(0xFFD97706)),
  developer('developer', 'Developer', Color(0xFF7C3AED)),
  mediaManager('media_manager', 'Media Manager', Color(0xFFDB2777)),
  mediaTeamMember('media_team_member', 'Media Team Member', Color(0xFF64748B));

  const UserRole(this.key, this.label, this.color);

  final String key;
  final String label;
  final Color color;

  bool get isAdmin => this == UserRole.admin;

  static UserRole fromKey(String? value) {
    return UserRole.values.firstWhere(
      (r) => r.key == value,
      orElse: () => UserRole.developer,
    );
  }

  static bool isValidKey(String? value) {
    return UserRole.values.any((r) => r.key == value);
  }
}

/// User account status values stored in Firestore.
enum UserStatus {
  active('active', 'Active'),
  inactive('inactive', 'Inactive');

  const UserStatus(this.key, this.label);

  final String key;
  final String label;

  static UserStatus fromKey(String? value) {
    return UserStatus.values.firstWhere(
      (s) => s.key == value,
      orElse: () => UserStatus.inactive,
    );
  }
}
