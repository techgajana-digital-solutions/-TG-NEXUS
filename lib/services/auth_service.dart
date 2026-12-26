import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:tg_nexus/firebase_options.dart';
import 'package:tg_nexus/models/app_user.dart';

class AuthServiceException implements Exception {
  const AuthServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    http.Client? httpClient,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _httpClient = httpClient ?? http.Client();

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final http.Client _httpClient;
  final StreamController<User?> _windowsAuthController =
      StreamController<User?>.broadcast();

  static bool get _useSafeWindowsAuthStream =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  Stream<User?> authStateChanges() async* {
    if (_useSafeWindowsAuthStream) {
      yield _auth.currentUser;
      yield* _windowsAuthController.stream;
    } else {
      yield* _auth.authStateChanges();
    }
  }

  User? get currentFirebaseUser => _auth.currentUser;

  Stream<AppUser?> watchUserProfile(String uid) {
    return _firestore.collection('users').doc(uid).snapshots().map((doc) {
      if (!doc.exists) return null;
      return AppUser.fromFirestore(doc);
    });
  }

  Future<AppUser?> fetchUserProfile(String uid) async {
    final doc = await _firestore.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return AppUser.fromFirestore(doc);
  }

  Future<String> _resolveEmailForLogin(String identifier) async {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty) {
      throw const AuthServiceException('Enter your email or username.');
    }
    if (trimmed.contains('@')) {
      return trimmed.toLowerCase();
    }
    final key = trimmed.toLowerCase();
    final snap = await _firestore.collection('login_lookup').doc(key).get();
    final email = (snap.data()?['email'] as String?)?.trim().toLowerCase() ?? '';
    if (!snap.exists || email.isEmpty) {
      throw AuthServiceException(
        'No account found for username "$trimmed". Please check your username or sign in with your email.',
      );
    }
    return email;
  }

  Future<AppUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    final resolvedEmail = await _resolveEmailForLogin(email);
    try {
      UserCredential credential;
      try {
        credential = await _auth.signInWithEmailAndPassword(
          email: resolvedEmail,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'internal-error' ||
            e.code == 'unknown' ||
            (e.message?.toLowerCase().contains('internal error') ?? false)) {
          final exactMessage = await _probeExactSignInError(
            email: resolvedEmail,
            password: password,
          );
          if (exactMessage != null) {
            throw AuthServiceException(exactMessage);
          }
          // Credentials are valid on Firebase REST API; clear stale local SDK
          // state and retry once on Windows Desktop.
          try {
            await _auth.signOut();
          } catch (_) {}
          credential = await _auth.signInWithEmailAndPassword(
            email: resolvedEmail,
            password: password,
          );
        } else {
          rethrow;
        }
      }
      final user = credential.user;
      if (user == null) {
        throw const AuthServiceException('Authentication failed.');
      }

      final profile = await fetchUserProfile(user.uid);
      if (profile == null) {
        await _auth.signOut();
        throw const AuthServiceException(
          'Your account has been deleted or removed from TG NEXUS by an Admin.',
        );
      }

      if (!profile.isActive) {
        await _auth.signOut();
        throw const AuthServiceException(
          'Your account has been deactivated by an Admin. Please contact your Admin to reactivate it.',
        );
      }

      if (profile.passwordSetupStatus != 'completed') {
        final resetSentAt = profile.passwordResetSentAt ?? profile.updatedAt;
        if (resetSentAt != null) {
          final pwdUpdatedAtMs = await _fetchPasswordUpdatedAtMs(user);
          if (pwdUpdatedAtMs == null ||
              pwdUpdatedAtMs <= resetSentAt.millisecondsSinceEpoch) {
            await _auth.signOut();
            throw AuthServiceException(
              'Your previous password has expired. Please set a new password '
              'using the setup email sent to ${profile.email} before signing in.',
            );
          }
        }

        _firestore.collection('users').doc(user.uid).update({
          'passwordSetupStatus': 'completed',
          'updatedAt': FieldValue.serverTimestamp(),
        }).catchError((_) {});
      }

      if (_useSafeWindowsAuthStream) {
        _windowsAuthController.add(user);
      }

      return profile;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'internal-error' ||
          e.code == 'unknown' ||
          (e.message?.toLowerCase().contains('internal error') ?? false)) {
        final exactMessage = await _probeExactSignInError(
          email: email.trim().toLowerCase(),
          password: password,
        );
        if (exactMessage != null) {
          throw AuthServiceException(exactMessage);
        }
      }
      throw AuthServiceException(_mapAuthError(e));
    }
  }

  Future<int?> _fetchPasswordUpdatedAtMs(User user) async {
    try {
      final idToken = await user.getIdToken();
      if (idToken == null) return null;
      final apiKey = DefaultFirebaseOptions.currentPlatform.apiKey;
      final uri = Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=$apiKey',
      );
      final response = await _httpClient.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'idToken': idToken}),
      );
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final users = decoded['users'] as List<dynamic>?;
      if (users == null || users.isEmpty) return null;
      final raw = (users.first as Map<String, dynamic>)['passwordUpdatedAt'];
      if (raw is num) return raw.toInt();
      if (raw is String) return int.tryParse(raw);
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _probeExactSignInError({
    required String email,
    required String password,
  }) async {
    try {
      final apiKey = DefaultFirebaseOptions.currentPlatform.apiKey;
      final uri = Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$apiKey',
      );
      final response = await _httpClient.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': password,
          'returnSecureToken': false,
        }),
      );
      if (response.statusCode == 200) return null;
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final rawMsg = (decoded['error']?['message'] as String?) ?? '';
      if (rawMsg.contains('USER_DISABLED')) {
        return 'Your account has been disabled or deactivated by an Admin.';
      }
      if (rawMsg.contains('EMAIL_NOT_FOUND')) {
        return 'This account does not exist or has been deleted by an Admin.';
      }
      if (rawMsg.contains('INVALID_LOGIN_CREDENTIALS') ||
          rawMsg.contains('INVALID_PASSWORD')) {
        return 'Invalid email or password.';
      }
      if (rawMsg.contains('TOO_MANY_ATTEMPTS_TRY_LATER')) {
        return 'Too many failed attempts. Please wait a moment and try again.';
      }
      if (rawMsg.contains('INVALID_EMAIL')) {
        return 'Please enter a valid email address.';
      }
      return rawMsg.isNotEmpty ? rawMsg : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on FirebaseAuthException catch (e) {
      throw AuthServiceException(_mapAuthError(e));
    }
  }

  Future<void> signOut() async {
    if (_useSafeWindowsAuthStream) {
      _windowsAuthController.add(null);
    }
    await _auth.signOut();
  }

  String _mapAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-not-found':
        return 'This account does not exist or has been deleted by an Admin.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Invalid email or password.';
      case 'user-disabled':
        return 'Your account has been disabled or deactivated by an Admin.';
      case 'too-many-requests':
        return 'Too many failed attempts. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Check your internet connection.';
      case 'internal-error':
      case 'unknown':
        return 'Unable to sign in right now. Please verify your email and password or try again.';
      default:
        return e.message ?? 'Authentication error (${e.code}).';
    }
  }
}
