import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../models/v5_models.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Remote Config Kill-Switches, Crashlytics & Performance
/// Allows the owner to flip features, tighten rate limits, or activate
/// maintenance mode live without shipping a Play Store update.
/// ----------------------------------------------------------------------------
class RemoteConfigTelemetryService extends ChangeNotifier {
  RemoteConfigTelemetryService._();
  static final RemoteConfigTelemetryService instance =
      RemoteConfigTelemetryService._();

  RemoteFeatureFlags _flags = const RemoteFeatureFlags();
  RemoteFeatureFlags get flags => _flags;

  bool _initialized = false;
  bool get initialized => _initialized;

  /// Bootstraps Crashlytics error hooks and fetches live Remote Config flags.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    // 1. Wire global Flutter error reporting to Crashlytics (safe in debug/test).
    try {
      FlutterError.onError = (details) {
        FlutterError.presentError(details);
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };
    } catch (_) {}

    // 2. Fetch & activate Remote Config kill-switches.
    await refreshFlags();
  }

  /// Pulls fresh Remote Config flags with safe production defaults.
  Future<void> refreshFlags() async {
    try {
      final rc = FirebaseRemoteConfig.instance;
      await rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 8),
          minimumFetchInterval: const Duration(minutes: 5),
        ),
      );
      await rc.setDefaults(const <String, Object>{
        'maintenance_mode': false,
        'maintenance_message':
            'GMCS CAMPUS is running a quick upgrade. Back in a few minutes.',
        'after_hours_enabled': true,
        'chai_table_enabled': true,
        'crush_radar_enabled': true,
        'popup_rooms_enabled': true,
        'spot_checkins_enabled': true,
        'max_image_upload_kb': 450,
        'max_voice_bitrate_kbps': 48,
        'chat_rate_limit_per_min': 24,
        'min_supported_build': 50,
      });
      await rc.fetchAndActivate();
      _flags = RemoteFeatureFlags(
        maintenanceMode: rc.getBool('maintenance_mode'),
        maintenanceMessage: rc.getString('maintenance_message'),
        afterHoursEnabled: rc.getBool('after_hours_enabled'),
        chaiTableEnabled: rc.getBool('chai_table_enabled'),
        crushRadarEnabled: rc.getBool('crush_radar_enabled'),
        popupRoomsEnabled: rc.getBool('popup_rooms_enabled'),
        spotCheckinsEnabled: rc.getBool('spot_checkins_enabled'),
        maxImageUploadKb: rc.getInt('max_image_upload_kb'),
        maxVoiceBitrateKbps: rc.getInt('max_voice_bitrate_kbps'),
        chatRateLimitPerMin: rc.getInt('chat_rate_limit_per_min'),
        minSupportedBuild: rc.getInt('min_supported_build'),
      );
      notifyListeners();
    } catch (_) {
      // Retain defaults when offline or running in unit tests.
    }
  }

  /// Overrides flags locally for testing or Owner live preview.
  void applyLocalOverride(RemoteFeatureFlags next) {
    _flags = next;
    notifyListeners();
  }

  /// Records a non-fatal error with structured campus context.
  Future<void> recordNonFatal(
    Object error,
    StackTrace stack, {
    String? reason,
  }) async {
    try {
      await FirebaseCrashlytics.instance.recordError(
        error,
        stack,
        reason: reason,
        fatal: false,
      );
    } catch (_) {}
  }

  /// Wraps an async operation in a Firebase Performance custom trace.
  Future<T> traceAsync<T>(
    String traceName,
    Future<T> Function() action, {
    Map<String, String>? attributes,
  }) async {
    Trace? trace;
    try {
      trace = FirebasePerformance.instance.newTrace(traceName);
      if (attributes != null) {
        for (final entry in attributes.entries) {
          trace.putAttribute(entry.key, entry.value);
        }
      }
      await trace.start();
    } catch (_) {
      trace = null;
    }
    try {
      return await action();
    } finally {
      try {
        await trace?.stop();
      } catch (_) {}
    }
  }
}

/// Full-screen maintenance overlay activated remotely via Remote Config.
class MaintenanceGate extends StatelessWidget {
  const MaintenanceGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: RemoteConfigTelemetryService.instance,
      builder: (context, _) {
        final flags = RemoteConfigTelemetryService.instance.flags;
        if (!flags.maintenanceMode) return child;
        return Scaffold(
          backgroundColor: C.bg,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.construction_rounded, color: C.brass, size: 48),
                  const SizedBox(height: 16),
                  Text('Quick Campus Pitstop', style: display(28)),
                  const SizedBox(height: 10),
                  Text(
                    flags.maintenanceMessage,
                    style: body(15, color: C.muted),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  ElevatedButton(
                    onPressed: RemoteConfigTelemetryService.instance.refreshFlags,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: C.brass,
                      foregroundColor: C.brassInk,
                    ),
                    child: const Text('Check Again'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
