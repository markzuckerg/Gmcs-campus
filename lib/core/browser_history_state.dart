/// Returns true when [state] is a Flutter Web engine history marker.
///
/// Flutter's single-entry browser history uses `{flutter: true}` and
/// `{origin: true, state: ...}`. Custom in-app history entries must not
/// fight those markers.
bool isFlutterHistoryState(Object? state) {
  if (state is! Map) return false;
  return state['flutter'] == true || state['origin'] == true;
}
