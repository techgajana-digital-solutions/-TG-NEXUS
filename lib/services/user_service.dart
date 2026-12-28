import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/firebase_options.dart';
import 'package:tg_nexus/models/app_user.dart';

class UserServiceException implements Exception {
  const UserServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class UserService {
  UserService({
    FirebaseFirestore? firestore,
    FirebaseAuth? primaryAuth,
  })  : _firestore = firestore ?? FirebaseFirestore.instance,
        _primaryAuth = primaryAuth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _primaryAuth;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection('users');
  CollectionReference<Map<String, dynamic>> get _lookupRef =>
      _firestore.collection('login_lookup');
  bool _lookupSynced = false;

  Stream<List<AppUser>> watchUsers() {
    return _usersRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) {
      final users = snap.docs.map(AppUser.fromFirestore).toList();
      if (!_lookupSynced && users.isNotEmpty) {
        _lookupSynced = true;
        _syncLoginLookup(users);
      }
      return users;
    });
  }

  Future<void> _syncLoginLookup(List<AppUser> users) async {
    try {
      final batch = _firestore.batch();
      for (final u in users) {
        final key = u.name.trim().toLowerCase();
        if (key.isEmpty || u.email.trim().isEmpty) continue;
        batch.set(
          _lookupRef.doc(key),
          {
            'email': u.email.trim().toLowerCase(),
            'uid': u.uid,
            'name': u.name.trim(),
            'updatedAt': FieldValue.serverTimestamp(),
          },
          SetOptions(merge: true),
        );
      }
      await batch.commit();
    } catch (_) {
      // Non-fatal background sync for existing users
    }
  }

  /// Creates a new user in Firebase Auth via an isolated secondary FirebaseApp
  /// so the currently signed-in Admin is never logged out, sends a real
  /// password setup email via Firebase Auth, and writes the user profile to
  /// Cloud Firestore.
  Future<AppUser> createUser({
    required String name,
    required String email,
    String phone = '',
    String managerId = '',
    String managerName = '',
    required UserRole role,
    required String createdByUid,
  }) async {
    final trimmedName = name.trim();
    final normalizedEmail = email.trim().toLowerCase();

    if (trimmedName.isEmpty) {
      throw const UserServiceException('Name is required.');
    }
    if (normalizedEmail.isEmpty || !normalizedEmail.contains('@')) {
      throw const UserServiceException('A valid email address is required.');
    }

    // Prevent duplicate email accounts in Firestore before touching Auth
    final existing = await _usersRef
        .where('email', isEqualTo: normalizedEmail)
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      throw const UserServiceException(
        'A user with this email address already exists.',
      );
    }

    final secondaryAppName =
        'tg_nexus_user_creator_${DateTime.now().microsecondsSinceEpoch}';
    FirebaseApp? secondaryApp;

    try {
      secondaryApp = await Firebase.initializeApp(
        name: secondaryAppName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);

      final ephemeralPassword = _generateEphemeralPassword();
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: ephemeralPassword,
      );

      final newFirebaseUser = credential.user;
      if (newFirebaseUser == null) {
        throw const UserServiceException(
          'Failed to create Firebase Authentication account.',
        );
      }

      await newFirebaseUser.updateDisplayName(trimmedName);
      await secondaryAuth.sendPasswordResetEmail(email: normalizedEmail);

      final appUser = AppUser(
        uid: newFirebaseUser.uid,
        name: trimmedName,
        email: normalizedEmail,
        phone: phone.trim(),
        managerId: (role == UserRole.developer || role == UserRole.mediaTeamMember)
            ? managerId.trim()
            : '',
        managerName: (role == UserRole.developer || role == UserRole.mediaTeamMember)
            ? managerName.trim()
            : '',
        role: role,
        status: UserStatus.active,
        passwordSetupStatus: 'pending',
        createdBy: createdByUid,
        updatedBy: createdByUid,
      );

      final batch = _firestore.batch();
      batch.set(_usersRef.doc(appUser.uid), appUser.toCreateFirestore());
      batch.set(_lookupRef.doc(trimmedName.toLowerCase()), {
        'email': normalizedEmail,
        'uid': appUser.uid,
        'name': trimmedName,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      return appUser;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        throw const UserServiceException(
          'An account with this email already exists in Firebase Authentication.',
        );
      }
      if (e.code == 'invalid-email') {
        throw const UserServiceException('Please enter a valid email address.');
      }
      throw UserServiceException(
        e.message ?? 'Failed to create user (${e.code}).',
      );
    } finally {
      if (secondaryApp != null) {
        try {
          await FirebaseAuth.instanceFor(app: secondaryApp).signOut();
        } catch (_) {}
        try {
          await secondaryApp.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> updateUser({
    required String uid,
    required String email,
    required String name,
    String phone = '',
    String managerId = '',
    String managerName = '',
    required UserRole role,
    required String updatedByUid,
  }) async {
    final trimmedName = name.trim();
    final normalizedEmail = email.trim().toLowerCase();
    if (trimmedName.isEmpty) {
      throw const UserServiceException('Name cannot be empty.');
    }
    if (normalizedEmail.isEmpty ||
        !normalizedEmail.contains('@') ||
        !normalizedEmail.contains('.')) {
      throw const UserServiceException('Please enter a valid email address.');
    }
    if (uid == updatedByUid && role != UserRole.admin) {
      throw const UserServiceException(
        'You cannot remove your own Admin role.',
      );
    }

    final dupCheck =
        await _usersRef.where('email', isEqualTo: normalizedEmail).get();
    if (dupCheck.docs.any((d) => d.id != uid)) {
      throw const UserServiceException(
        'Another user with this email already exists.',
      );
    }

    final existingDoc = await _usersRef.doc(uid).get();
    final existingData = existingDoc.data() ?? <String, dynamic>{};
    final oldName = (existingData['name'] as String?)?.trim() ?? '';
    final oldEmail =
        (existingData['email'] as String?)?.trim().toLowerCase() ?? '';
    final emailChanged = normalizedEmail != oldEmail;

    if (!emailChanged) {
      final batch = _firestore.batch();
      batch.update(_usersRef.doc(uid), {
        'name': trimmedName,
        'phone': phone.trim(),
        'managerId':
            (role == UserRole.developer || role == UserRole.mediaTeamMember)
                ? managerId.trim()
                : '',
        'managerName':
            (role == UserRole.developer || role == UserRole.mediaTeamMember)
                ? managerName.trim()
                : '',
        'role': role.key,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': updatedByUid,
      });
      if (oldName.isNotEmpty &&
          oldName.toLowerCase() != trimmedName.toLowerCase()) {
        batch.delete(_lookupRef.doc(oldName.toLowerCase()));
      }
      batch.set(_lookupRef.doc(trimmedName.toLowerCase()), {
        'email': normalizedEmail,
        'uid': uid,
        'name': trimmedName,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
      return;
    }

    if (uid == updatedByUid) {
      throw const UserServiceException(
        'Cannot change your own signed-in Admin email from here.',
      );
    }

    await _provisionEmailAndMigrateUser(
      oldUid: uid,
      name: trimmedName,
      phone: phone.trim(),
      managerId: (role == UserRole.developer || role == UserRole.mediaTeamMember)
          ? managerId.trim()
          : '',
      managerName: (role == UserRole.developer || role == UserRole.mediaTeamMember)
          ? managerName.trim()
          : '',
      normalizedEmail: normalizedEmail,
      role: role,
      existingData: existingData,
      updatedByUid: updatedByUid,
      allowAlreadyInUse: false,
    );
  }

  Future<void> _provisionEmailAndMigrateUser({
    required String oldUid,
    required String name,
    String phone = '',
    String managerId = '',
    String managerName = '',
    required String normalizedEmail,
    required UserRole role,
    required Map<String, dynamic> existingData,
    required String updatedByUid,
    required bool allowAlreadyInUse,
  }) async {
    final oldName = (existingData['name'] as String?)?.trim() ?? '';
    final oldEmail =
        (existingData['email'] as String?)?.trim().toLowerCase() ?? '';
    final secondaryAppName =
        'tg_nexus_user_email_${DateTime.now().microsecondsSinceEpoch}';
    FirebaseApp? secondaryApp;
    try {
      secondaryApp = await Firebase.initializeApp(
        name: secondaryAppName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: _generateEphemeralPassword(),
      );
      final newFirebaseUser = credential.user;
      if (newFirebaseUser == null) {
        throw const UserServiceException(
          'Failed to create Firebase Authentication account for the email.',
        );
      }

      await newFirebaseUser.updateDisplayName(name);
      await secondaryAuth.sendPasswordResetEmail(email: normalizedEmail);

      final newUid = newFirebaseUser.uid;
      final batch = _firestore.batch();
      batch.set(_usersRef.doc(newUid), {
        'uid': newUid,
        'name': name,
        'email': normalizedEmail,
        'phone': phone.isNotEmpty
            ? phone
            : ((existingData['phone'] as String?) ?? ''),
        'managerId':
            (role == UserRole.developer || role == UserRole.mediaTeamMember)
                ? managerId
                : '',
        'managerName':
            (role == UserRole.developer || role == UserRole.mediaTeamMember)
                ? managerName
                : '',
        'role': role.key,
        'status': (existingData['status'] as String?) ?? UserStatus.active.key,
        'passwordSetupStatus': 'pending',
        'passwordResetSentAt': FieldValue.serverTimestamp(),
        'createdBy': (existingData['createdBy'] as String?) ?? updatedByUid,
        'createdAt': existingData['createdAt'] ?? FieldValue.serverTimestamp(),
        'updatedBy': updatedByUid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.delete(_usersRef.doc(oldUid));

      if (oldName.isNotEmpty && oldName.toLowerCase() != name.toLowerCase()) {
        batch.delete(_lookupRef.doc(oldName.toLowerCase()));
      }
      if (oldEmail.isNotEmpty) {
        batch.delete(_lookupRef.doc(oldEmail));
      }
      batch.set(_lookupRef.doc(name.toLowerCase()), {
        'email': normalizedEmail,
        'uid': newUid,
        'name': name,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final stagesSnap = await _firestore
          .collection('crm_stages')
          .where('ownerId', isEqualTo: oldUid)
          .get();
      for (final doc in stagesSnap.docs) {
        batch.update(doc.reference, {'ownerId': newUid});
      }

      final createdLeadsSnap = await _firestore
          .collection('crm_leads')
          .where('createdBy', isEqualTo: oldUid)
          .get();
      for (final doc in createdLeadsSnap.docs) {
        batch.update(doc.reference, {
          'createdBy': newUid,
          'createdByName': name,
        });
      }

      final assignedLeadsSnap = await _firestore
          .collection('crm_leads')
          .where('assignedTo', isEqualTo: oldUid)
          .get();
      for (final doc in assignedLeadsSnap.docs) {
        batch.update(doc.reference, {
          'assignedTo': newUid,
          'assignedToName': name,
        });
      }

      for (final col in const ['meetings', 'todos', 'quotations']) {
        final colSnap = await _firestore
            .collection(col)
            .where('createdBy', isEqualTo: oldUid)
            .get();
        for (final doc in colSnap.docs) {
          batch.update(doc.reference, {
            'createdBy': newUid,
            'createdByName': name,
          });
        }
      }

      await batch.commit();
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        if (allowAlreadyInUse) {
          await _primaryAuth.sendPasswordResetEmail(email: normalizedEmail);
          await _usersRef.doc(oldUid).update({
            'passwordSetupStatus': 'pending',
            'passwordResetSentAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
            'updatedBy': updatedByUid,
          });
          return;
        }
        throw const UserServiceException(
          'An account with this email already exists in Firebase Authentication.',
        );
      }
      if (e.code == 'invalid-email') {
        throw const UserServiceException('Please enter a valid email address.');
      }
      throw UserServiceException(
        e.message ?? 'Failed to send setup email (${e.code}).',
      );
    } finally {
      if (secondaryApp != null) {
        try {
          await FirebaseAuth.instanceFor(app: secondaryApp).signOut();
        } catch (_) {}
        try {
          await secondaryApp.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> toggleUserStatus({
    required String uid,
    required UserStatus newStatus,
    required String updatedByUid,
  }) async {
    if (uid == updatedByUid && newStatus == UserStatus.inactive) {
      throw const UserServiceException(
        'You cannot deactivate your own Admin account.',
      );
    }

    await _usersRef.doc(uid).update({
      'status': newStatus.key,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': updatedByUid,
    });
  }

  Future<void> resendPasswordSetupEmail({
    required String uid,
    required String email,
    required String updatedByUid,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final existingDoc = await _usersRef.doc(uid).get();
    final existingData = existingDoc.data() ?? <String, dynamic>{};
    final name = (existingData['name'] as String?)?.trim() ?? '';
    final role = UserRole.fromKey(existingData['role'] as String?);
    await _provisionEmailAndMigrateUser(
      oldUid: uid,
      name: name,
      normalizedEmail: normalizedEmail,
      role: role,
      existingData: existingData,
      updatedByUid: updatedByUid,
      allowAlreadyInUse: true,
    );
  }

  Future<void> deleteUser({
    required AppUser targetUser,
    required String currentAdminUid,
  }) async {
    if (targetUser.uid == currentAdminUid) {
      throw const UserServiceException(
        'You cannot delete your own Admin account.',
      );
    }

    final batch = _firestore.batch();
    batch.delete(_usersRef.doc(targetUser.uid));
    final lookupKey = targetUser.name.trim().toLowerCase();
    if (lookupKey.isNotEmpty) {
      batch.delete(_lookupRef.doc(lookupKey));
    }

    final stagesSnap = await _firestore
        .collection('crm_stages')
        .where('ownerId', isEqualTo: targetUser.uid)
        .get();
    for (final doc in stagesSnap.docs) {
      batch.delete(doc.reference);
    }

    await batch.commit();
  }

  /// Updates only permitted personal profile fields for the currently signed-in user.
  Future<void> updateOwnProfile({
    required String uid,
    required String name,
    required String phone,
    required String designation,
    required String bio,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const UserServiceException('Name is required.');
    }

    await _usersRef.doc(uid).update({
      'name': trimmedName,
      'phone': phone.trim(),
      'designation': designation.trim(),
      'bio': bio.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    try {
      await _primaryAuth.currentUser?.updateDisplayName(trimmedName);
    } catch (_) {}
  }

  String _generateEphemeralPassword() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#\$%^&*';
    final random = Random.secure();
    return List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
  }
}
