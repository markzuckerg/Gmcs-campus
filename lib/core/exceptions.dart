import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

class CampusException implements Exception {
  const CampusException(this.message);
  final String message;

  @override
  String toString() => message;
}

String humanError(Object error) {
  if (error is CampusException) return error.message;

  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-verification-code':
        return 'That code is wrong.';
      case 'too-many-requests':
        return 'Too many tries. Wait a bit.';
      case 'invalid-phone-number':
        return 'Enter a 10-digit Indian mobile number.';
      case 'network-request-failed':
        return "Can't reach campus. Check your connection.";
      case 'session-expired':
        return 'That code expired. Ask for a new one.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is wrong.';
      case 'email-already-in-use':
        return 'That email already has an account. Sign in instead.';
      case 'weak-password':
        return 'Use a password with at least 6 characters.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled yet.';
      case 'missing-password':
        return 'Enter your password.';
    }
    return 'Something went wrong.';
  }

  if (error is FirebaseFunctionsException) {
    final msg = error.message ?? '';
    return msg.isEmpty ? 'Something went wrong.' : msg;
  }

  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return "You can't do that right now (you may be muted or blocked).";
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return "Can't reach campus. Check your connection.";
      case 'resource-exhausted':
        return 'Slow down a second.';
    }
    return 'Something went wrong.';
  }

  final raw = error.toString();
  if (raw.contains('PERMISSION_DENIED')) {
    return "You can't do that right now.";
  }
  if (raw.contains('UNAVAILABLE') || raw.toLowerCase().contains('network')) {
    return "Can't reach campus. Check your connection.";
  }
  return 'Something went wrong.';
}

Future<String?> guarded(Future<void> Function() action) async {
  try {
    await action();
    return null;
  } catch (e) {
    return humanError(e);
  }
}
