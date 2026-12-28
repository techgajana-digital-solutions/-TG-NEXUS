import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tg_nexus/core/constants/roles.dart';

class AppUser {
  const AppUser({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.status,
    required this.passwordSetupStatus,
    this.phone = '',
    this.designation = '',
    this.bio = '',
    this.managerId = '',
    this.managerName = '',
    this.passwordResetSentAt,
    this.createdAt,
    this.updatedAt,
    this.createdBy,
    this.updatedBy,
  });

  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final UserStatus status;
  final String passwordSetupStatus;
  final String phone;
  final String designation;
  final String bio;
  final String managerId;
  final String managerName;
  final DateTime? passwordResetSentAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? createdBy;
  final String? updatedBy;

  bool get isActive => status == UserStatus.active;
  bool get isAdmin => role == UserRole.admin;

  factory AppUser.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? <String, dynamic>{};
    return AppUser(
      uid: (data['uid'] as String?) ?? doc.id,
      name: (data['name'] as String?) ?? '',
      email: (data['email'] as String?) ?? '',
      role: UserRole.fromKey(data['role'] as String?),
      status: UserStatus.fromKey(data['status'] as String?),
      passwordSetupStatus:
          (data['passwordSetupStatus'] as String?) ?? 'pending',
      phone: (data['phone'] as String?) ?? '',
      designation: (data['designation'] as String?) ?? '',
      bio: (data['bio'] as String?) ?? '',
      managerId: (data['managerId'] as String?) ?? '',
      managerName: (data['managerName'] as String?) ?? '',
      passwordResetSentAt:
          (data['passwordResetSentAt'] as Timestamp?)?.toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (data['updatedAt'] as Timestamp?)?.toDate(),
      createdBy: data['createdBy'] as String?,
      updatedBy: data['updatedBy'] as String?,
    );
  }

  Map<String, dynamic> toCreateFirestore() {
    return {
      'uid': uid,
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'phone': phone.trim(),
      'managerId': managerId.trim(),
      'managerName': managerName.trim(),
      'role': role.key,
      'status': status.key,
      'passwordSetupStatus': passwordSetupStatus,
      'passwordResetSentAt': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
      'createdBy': createdBy,
      'updatedBy': updatedBy ?? createdBy,
    };
  }

  AppUser copyWith({
    String? name,
    UserRole? role,
    UserStatus? status,
    String? passwordSetupStatus,
  }) {
    return AppUser(
      uid: uid,
      name: name ?? this.name,
      email: email,
      role: role ?? this.role,
      status: status ?? this.status,
      passwordSetupStatus: passwordSetupStatus ?? this.passwordSetupStatus,
      createdAt: createdAt,
      updatedAt: updatedAt,
      createdBy: createdBy,
      updatedBy: updatedBy,
    );
  }
}
