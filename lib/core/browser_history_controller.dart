/// Tracks Flutter route depth against extra browser history entries.
///
/// Platform code supplies [pushHistoryEntry] and [goBackInHistory]. Tests can
/// drive the same accounting without a browser.
class BrowserHistoryController {
  BrowserHistoryController({
    required this.pushHistoryEntry,
    required this.goBackInHistory,
  });

  final void Function() pushHistoryEntry;
  final void Function() goBackInHistory;

  int routeCount = 0;
  int historyExtras = 0;
  int pendingAppBacks = 0;
  bool handlingBrowserBack = false;

  int get extraRoutes => routeCount > 0 ? routeCount - 1 : 0;

  void onRootPush() {
    routeCount = 1;
  }

  void onPush() {
    routeCount += 1;
    if (handlingBrowserBack) return;
    historyExtras += 1;
    pushHistoryEntry();
  }

  void onPopOrRemove() {
    if (routeCount > 0) routeCount -= 1;
    if (handlingBrowserBack) {
      if (historyExtras > 0) historyExtras -= 1;
      return;
    }
    if (historyExtras > extraRoutes) {
      pendingAppBacks += 1;
      historyExtras -= 1;
      goBackInHistory();
    }
  }

  /// Returns true when this popstate came from an in-app pop/back sync.
  bool consumeAppInitiatedPopState() {
    if (pendingAppBacks <= 0) return false;
    pendingAppBacks -= 1;
    return true;
  }

  void restoreHistoryAfterBlockedPop() {
    // The browser already moved back, but Flutter kept the route, so put the
    // matching history entry back without changing [historyExtras].
    pushHistoryEntry();
  }
}
