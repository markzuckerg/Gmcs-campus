import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'constants.dart';

class CampusPreferences {
  static SharedPreferences? _prefs;
  static final Map<String, Timer> _draftTimers = {};

  static Future<SharedPreferences?> _instance() async {
    if (_prefs != null) return _prefs;
    try {
      _prefs = await SharedPreferences.getInstance();
      return _prefs;
    } catch (_) {
      return null;
    }
  }

  static Future<String> loadDraft(String key) async {
    final p = await _instance();
    return p?.getString('draft_$key') ?? '';
  }

  static void saveDraftDebounced(String key, String value) {
    _draftTimers[key]?.cancel();
    _draftTimers[key] = Timer(const Duration(milliseconds: 350), () {
      saveDraftNow(key, value);
    });
  }

  static Future<void> saveDraftNow(String key, String value) async {
    _draftTimers[key]?.cancel();
    _draftTimers.remove(key);
    final p = await _instance();
    if (p == null) return;
    final trimmed = value.length > AppConstants.maxDraftLength
        ? value.substring(0, AppConstants.maxDraftLength)
        : value;
    if (trimmed.isEmpty) {
      await p.remove('draft_$key');
    } else {
      await p.setString('draft_$key', trimmed);
    }
  }

  static Future<bool> termsAccepted() async {
    final p = await _instance();
    return p?.getBool('terms_v1') ?? false;
  }

  static Future<void> setTermsAccepted() async {
    final p = await _instance();
    await p?.setBool('terms_v1', true);
  }

  static Future<bool> hostelDataSaver() async {
    final p = await _instance();
    return p?.getBool('hostel_data_saver') ?? false;
  }

  static Future<void> setHostelDataSaver(bool enabled) async {
    final p = await _instance();
    await p?.setBool('hostel_data_saver', enabled);
  }
}
