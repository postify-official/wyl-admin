import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../core/utils/errors.dart';
import '../../data/models/admin_user.dart';

enum AuthStatus { loading, signedOut, authorized }

/// Email + password sign-in guarded by the `admins/{uid}` document.
///
/// A person is an admin when (1) they can sign in with Firebase Auth and
/// (2) a document `admins/{their uid}` exists and is not `disabled: true`.
/// The router listens to this controller, so every page is protected.
class AuthController extends ChangeNotifier {
  AuthController(this._auth, this._db) {
    _sub = _auth.authStateChanges().listen(_onUser);
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  StreamSubscription<User?>? _sub;

  AuthStatus status = AuthStatus.loading;
  AdminUser? admin;

  /// True from pressing "Sign in" until the admin check is finished.
  bool busy = false;

  /// Message shown on the login page (wrong password, not an admin, ...).
  String? notice;

  /// Only valid while [status] is [AuthStatus.authorized].
  AdminUser get currentAdmin => admin!;

  Future<void> _onUser(User? user) async {
    if (user == null) {
      admin = null;
      busy = false;
      status = AuthStatus.signedOut;
      notifyListeners();
      return;
    }
    try {
      final snap = await _db.collection('admins').doc(user.uid).get();
      final data = snap.data();
      if (!snap.exists || data?['disabled'] == true) {
        notice = snap.exists
            ? 'This admin account has been disabled.'
            : 'This account does not have admin access.';
        busy = false;
        await _auth.signOut();
        return;
      }
      admin = AdminUser.fromMap(user.uid, user.email ?? '', data);
      notice = null;
      busy = false;
      status = AuthStatus.authorized;
      notifyListeners();
    } catch (e) {
      notice = 'Could not check admin access. ${describeError(e)}';
      busy = false;
      await _auth.signOut();
    }
  }

  Future<void> signIn(
    String email,
    String password, {
    bool remember = true,
  }) async {
    busy = true;
    notice = null;
    notifyListeners();
    try {
      // Web only. LOCAL survives closing the browser, SESSION ends with the tab.
      // Android / iOS always keep the user signed in.
      if (kIsWeb) {
        await _auth.setPersistence(
          remember ? Persistence.LOCAL : Persistence.SESSION,
        );
      }
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      // The auth listener finishes the job (admin check, status change).
    } on FirebaseAuthException catch (e) {
      busy = false;
      notice = authMessage(e);
      notifyListeners();
    } catch (e) {
      busy = false;
      notice = describeError(e);
      notifyListeners();
    }
  }

  /// Returns an error message or null when the reset email was sent.
  Future<String?> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
      return null;
    } on FirebaseAuthException catch (e) {
      return authMessage(e);
    } catch (e) {
      return describeError(e);
    }
  }

  Future<void> signOut() => _auth.signOut();

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
