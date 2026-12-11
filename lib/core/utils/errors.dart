import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;

/// A readable business-rule failure (shown to the admin as is).
class AdminActionException implements Exception {
  const AdminActionException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Turns any error into one sentence for the admin.
String describeError(Object e) {
  if (e is AdminActionException) return e.message;
  if (e is FirebaseAuthException) return authMessage(e);
  if (e is FirebaseException) {
    switch (e.code) {
      case 'permission-denied':
        return 'Firestore refused this action. Publish the rules from '
            'firestore.rules (see README) and make sure your account has an '
            'admins/{uid} document.';
      case 'unavailable':
      case 'deadline-exceeded':
        return 'No connection to the server. Check your internet and retry.';
      case 'failed-precondition':
        return 'Firestore needs an index for this query. ${e.message ?? ''}'
            .trim();
      case 'aborted':
        return 'The data changed while saving. Please try again.';
      default:
        return e.message ?? 'Something went wrong (${e.code}).';
    }
  }
  final text = e.toString();
  return text.length > 220 ? '${text.substring(0, 220)}…' : text;
}

String authMessage(FirebaseAuthException e) {
  switch (e.code) {
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
    case 'invalid-email':
      return 'Email or password is incorrect.';
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'too-many-requests':
      return 'Too many attempts. Wait a few minutes and try again.';
    case 'network-request-failed':
      return 'No connection. Check your internet and try again.';
    default:
      return e.message ?? 'Sign-in failed (${e.code}).';
  }
}
