import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Biometric Lock, Decoy PIN & Quick-Hide Panic Engine
/// - Fingerprint / Face ID app lock via `local_auth`
/// - 4-digit fallback PIN (stored as salted SHA-256 hash, never plaintext)
/// - Optional 4-digit Decoy PIN: opens a realistic "Anatomy Study Flashcards"
///   screen if someone pressures you to unlock the app
/// - Instant Quick-Hide Panic Switch (double-tap header to disguise screen)
/// ----------------------------------------------------------------------------
enum PinCheckOutcome { invalid, unlocked, decoyMode }

class PrivacyLockService extends ChangeNotifier {
  PrivacyLockService({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  static const _kEnabledKey = 'v5_lock_enabled';
  static const _kBiometricKey = 'v5_lock_biometric';
  static const _kPinHashKey = 'v5_lock_pin_hash';
  static const _kDecoyHashKey = 'v5_lock_decoy_hash';
  static const _kPinSalt = 'gmcs_v5_pin_salt_91';

  bool _lockEnabled = false;
  bool _biometricEnabled = true;
  bool _isLocked = false;
  bool _decoyActive = false;
  String _pinHash = '';
  String _decoyPinHash = '';

  bool get lockEnabled => _lockEnabled;
  bool get biometricEnabled => _biometricEnabled;
  bool get isLocked => _isLocked;
  bool get decoyActive => _decoyActive;
  bool get hasPin => _pinHash.isNotEmpty;
  bool get hasDecoyPin => _decoyPinHash.isNotEmpty;

  static String hashPin(String pin) {
    return sha256.convert(utf8.encode('$_kPinSalt::${pin.trim()}')).toString();
  }

  Future<void> init() async {
    final sp = await SharedPreferences.getInstance();
    _lockEnabled = sp.getBool(_kEnabledKey) ?? false;
    _biometricEnabled = sp.getBool(_kBiometricKey) ?? true;
    _pinHash = sp.getString(_kPinHashKey) ?? '';
    _decoyPinHash = sp.getString(_kDecoyHashKey) ?? '';
    _isLocked = _lockEnabled && _pinHash.isNotEmpty;
    _decoyActive = false;
    notifyListeners();
  }

  /// Configures primary 4-digit PIN and optional 4-digit Decoy PIN.
  Future<void> configurePins({
    required String primaryPin,
    String? decoyPin,
    bool enableBiometrics = true,
  }) async {
    if (!RegExp(r'^\d{4}$').hasMatch(primaryPin)) {
      throw ArgumentError('Primary PIN must be exactly 4 digits.');
    }
    if (decoyPin != null && decoyPin.isNotEmpty) {
      if (!RegExp(r'^\d{4}$').hasMatch(decoyPin)) {
        throw ArgumentError('Decoy PIN must be exactly 4 digits.');
      }
      if (decoyPin == primaryPin) {
        throw ArgumentError('Decoy PIN must be different from your primary PIN.');
      }
    }

    _pinHash = hashPin(primaryPin);
    _decoyPinHash =
        (decoyPin != null && decoyPin.isNotEmpty) ? hashPin(decoyPin) : '';
    _lockEnabled = true;
    _biometricEnabled = enableBiometrics;
    _isLocked = false;
    _decoyActive = false;

    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_kEnabledKey, true);
    await sp.setBool(_kBiometricKey, enableBiometrics);
    await sp.setString(_kPinHashKey, _pinHash);
    await sp.setString(_kDecoyHashKey, _decoyPinHash);
    notifyListeners();
  }

  /// Disables app lock completely.
  Future<void> disableLock() async {
    _lockEnabled = false;
    _isLocked = false;
    _decoyActive = false;
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_kEnabledKey, false);
    notifyListeners();
  }

  /// Locks the app immediately (called on lifecycle pause or manual lock).
  void lockNow() {
    if (!_lockEnabled || _pinHash.isEmpty) return;
    _isLocked = true;
    _decoyActive = false;
    notifyListeners();
  }

  /// Instant Quick-Hide Panic gesture: switches immediately to Anatomy Flashcards disguise.
  void triggerQuickHidePanic() {
    _decoyActive = true;
    _isLocked = false;
    notifyListeners();
  }

  /// Exits Quick-Hide disguise back into lock gate (or app if unlocked).
  void exitDecoyDisguise() {
    _decoyActive = false;
    if (_lockEnabled && _pinHash.isNotEmpty) {
      _isLocked = true;
    }
    notifyListeners();
  }

  /// Evaluates an entered 4-digit PIN against primary and decoy hashes.
  PinCheckOutcome verifyPin(String enteredPin) {
    final digest = hashPin(enteredPin);
    if (_pinHash.isNotEmpty && digest == _pinHash) {
      _isLocked = false;
      _decoyActive = false;
      notifyListeners();
      return PinCheckOutcome.unlocked;
    }
    if (_decoyPinHash.isNotEmpty && digest == _decoyPinHash) {
      _isLocked = false;
      _decoyActive = true;
      notifyListeners();
      return PinCheckOutcome.decoyMode;
    }
    return PinCheckOutcome.invalid;
  }

  /// Prompts system Face ID / Fingerprint authentication.
  Future<bool> authenticateWithBiometrics() async {
    if (!_biometricEnabled) return false;
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (!supported || !canCheck) return false;
      final ok = await _localAuth.authenticate(
        localizedReason: 'Unlock GMCS CAMPUS',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: true,
        ),
      );
      if (ok) {
        _isLocked = false;
        _decoyActive = false;
        notifyListeners();
      }
      return ok;
    } catch (_) {
      return false;
    }
  }
}
