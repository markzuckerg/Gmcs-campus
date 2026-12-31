import 'package:material_ui/material_ui.dart';

/// No-op history observer used on Android, iOS, and VM tests.
final NavigatorObserver campusBrowserHistoryObserver = NavigatorObserver();

/// Browser history sync is web-only. Native back buttons stay on Flutter's
/// default navigator handling.
void attachCampusBrowserHistory(GlobalKey<NavigatorState> navigatorKey) {}

/// No-op on Android, iOS, and VM tests.
void recordCampusHistoryStep() {}

/// No-op on Android, iOS, and VM tests.
void pushCampusHistoryStep() {}

/// No-op on Android, iOS, and VM tests.
void dropCampusHistoryStep([int steps = 1]) {}

/// No-op on Android, iOS, and VM tests.
void setCampusRootBackHandler(bool Function()? handler) {}
