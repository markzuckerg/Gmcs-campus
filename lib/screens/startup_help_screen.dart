import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/browser_history.dart';
import '../core/theme.dart';
import '../widgets/campus_widgets.dart';

/// Admin contact shown on the session startup help screen.
const String kCampusAdminEmail = 'whhahwhw77@gmail.com';

/// Session-only flag so Back navigation cannot resurrect the startup notice.
bool _startupHelpDismissed = false;

/// Resets the session help-screen flag. Used by widget tests.
@visibleForTesting
void resetStartupHelpDismissal() {
  _startupHelpDismissed = false;
}

/// Shows [StartupHelpScreen] once per app session, then the normal campus flow.
class StartupHelpGate extends StatefulWidget {
  const StartupHelpGate({super.key, required this.child});
  final Widget child;

  @override
  State<StartupHelpGate> createState() => _StartupHelpGateState();
}

class _StartupHelpGateState extends State<StartupHelpGate> {
  @override
  Widget build(BuildContext context) {
    if (_startupHelpDismissed) return widget.child;
    return StartupHelpScreen(
      onNext: () {
        recordCampusHistoryStep();
        setState(() => _startupHelpDismissed = true);
      },
    );
  }
}

/// Brief notice shown when the app opens, before Terms, login, or Home.
class StartupHelpScreen extends StatefulWidget {
  const StartupHelpScreen({super.key, required this.onNext});
  final VoidCallback onNext;

  @override
  State<StartupHelpScreen> createState() => _StartupHelpScreenState();
}

class _StartupHelpScreenState extends State<StartupHelpScreen> {
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyEmail() async {
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
    await Clipboard.setData(const ClipboardData(text: kCampusAdminEmail));
  }

  @override
  Widget build(BuildContext context) {
    return PlainPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(),
          Text('NEED A HAND?', style: label()),
          const SizedBox(height: 12),
          Text('Contact the admin', style: display(40)),
          const SizedBox(height: 16),
          Text(
            'If you need help with password resets, name changes, or any '
            'feedback or issues, contact the admin.',
            style: body(15, color: C.muted, height: 1.5),
          ),
          const SizedBox(height: 16),
          Material(
            color: C.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(kRadius),
              side: BorderSide(color: C.line),
            ),
            child: InkWell(
              onTap: _copyEmail,
              borderRadius: BorderRadius.circular(kRadius),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        kCampusAdminEmail,
                        style: body(15.5),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      _copied ? 'Copied' : 'Copy',
                      style: body(
                        14,
                        color: C.brass,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tap the email to copy it.',
            style: body(12.5, color: C.muted, height: 1.4),
          ),
          const Spacer(),
          FilledButton(
            onPressed: widget.onNext,
            child: const Text('Next'),
          ),
        ],
      ),
    );
  }
}
