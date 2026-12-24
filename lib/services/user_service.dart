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
    required String name,
    required UserRole role,
    required String updatedByUid,
  }) async {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) {
      throw const UserServiceException('Name cannot be empty.');
    }
    if (uid == updatedByUid && role != UserRole.admin) {
      throw const UserServiceException(
        'You cannot remove your own Admin role.',
      );
    }

    final existingDoc = await _usersRef.doc(uid).get();
    final oldName = (existingDoc.data()?['name'] as String?)?.trim() ?? '';
    final email =
        (existingDoc.data()?['email'] as String?)?.trim().toLowerCase() ?? '';

    final batch = _firestore.batch();
    batch.update(_usersRef.doc(uid), {
      'name': trimmedName,
      'role': role.key,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': updatedByUid,
    });
    if (oldName.isNotEmpty &&
        oldName.toLowerCase() != trimmedName.toLowerCase()) {
      batch.delete(_lookupRef.doc(oldName.toLowerCase()));
    }
    if (email.isNotEmpty) {
      batch.set(_lookupRef.doc(trimmedName.toLowerCase()), {
        'email': email,
        'uid': uid,
        'name': trimmedName,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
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
    try {
      await _primaryAuth.sendPasswordResetEmail(
        email: email.trim().toLowerCase(),
      );
      await _usersRef.doc(uid).update({
        'passwordSetupStatus': 'pending',
        'passwordResetSentAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': updatedByUid,
      });
    } on FirebaseAuthException catch (e) {
      throw UserServiceException(
        e.message ?? 'Failed to send password setup email (${e.code}).',
      );
    }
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

  String _generateEphemeralPassword() {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#\$%^&*';
    final random = Random.secure();
    return List.generate(32, (_) => chars[random.nextInt(chars.length)]).join();
  }
}
