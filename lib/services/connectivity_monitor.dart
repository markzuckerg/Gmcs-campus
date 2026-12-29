import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Broadcasts real-time online/offline status across the app.
class ConnectivityMonitor extends ChangeNotifier {
  ConnectivityMonitor() {
    _init();
  }

  final Connectivity _connectivity = Connectivity();
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _isOffline = false;

  bool get isOffline => _isOffline;

  Future<void> _init() async {
    try {
      final initial = await _connectivity.checkConnectivity();
      _update(initial);
      _sub = _connectivity.onConnectivityChanged.listen(_update);
    } catch (_) {}
  }

  void _update(List<ConnectivityResult> results) {
    final offline =
        results.isEmpty || results.every((r) => r == ConnectivityResult.none);
    if (offline != _isOffline) {
      _isOffline = offline;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
