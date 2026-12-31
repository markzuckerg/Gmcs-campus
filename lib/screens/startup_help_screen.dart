import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/browser_history.dart';
import '../core/startup_intro_audio.dart';
import '../core/theme.dart';
import '../widgets/campus_widgets.dart';

/// Admin contact shown on the session startup help screen.
const String kCampusAdminEmail = 'whhahwhw77@gmail.com';

enum _CampusStartupStep { help, dedication, college, app }

/// Session-only step so Back navigation cannot resurrect a finished startup flow.
_CampusStartupStep _campusStartupStep = _CampusStartupStep.help;

_StartupHelpGateState? _startupGate;

/// Resets the session startup screens. Used by widget tests.
@visibleForTesting
void resetStartupHelpDismissal() {
  _campusStartupStep = _CampusStartupStep.help;
  unawaited(CampusIntroAudio.instance.resetSession());
}

bool _handleStartupRootBack() {
  if (_campusStartupStep == _CampusStartupStep.college) {
    _campusStartupStep = _CampusStartupStep.dedication;
    _startupGate?._refresh();
    return true;
  }
  if (_campusStartupStep == _CampusStartupStep.dedication) {
    _campusStartupStep = _CampusStartupStep.help;
    _startupGate?._refresh();
    return true;
  }
  return false;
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
  void initState() {
    super.initState();
    _startupGate = this;
    setCampusRootBackHandler(_handleStartupRootBack);
  }

  @override
  void dispose() {
    if (_startupGate == this) {
      _startupGate = null;
      setCampusRootBackHandler(null);
    }
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _goTo(_CampusStartupStep step) {
    pushCampusHistoryStep();
    setState(() => _campusStartupStep = step);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: CampusIntroAudio.instance,
      builder: (context, _) {
        final Widget body;
        switch (_campusStartupStep) {
          case _CampusStartupStep.help:
            body = StartupHelpScreen(
              onNext: () {
                unawaited(CampusIntroAudio.instance.startFromGesture());
                _goTo(_CampusStartupStep.dedication);
              },
            );
          case _CampusStartupStep.dedication:
            body = PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) return;
                _campusStartupStep = _CampusStartupStep.help;
                _refresh();
              },
              child: DedicationScreen(
                onNext: () => _goTo(_CampusStartupStep.college),
              ),
            );
          case _CampusStartupStep.college:
            body = PopScope(
              canPop: false,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) return;
                _campusStartupStep = _CampusStartupStep.dedication;
                _refresh();
              },
              child: CollegePickerScreen(
                onSelectGmcs: () {
                  setState(() => _campusStartupStep = _CampusStartupStep.app);
                  dropCampusHistoryStep(2);
                },
              ),
            );
          case _CampusStartupStep.app:
            body = widget.child;
        }
        if (!CampusIntroAudio.instance.showToggle) return body;
        return Stack(
          children: [
            body,
            const Positioned(
              top: 8,
              right: 8,
              child: SafeArea(child: _IntroMuteButton()),
            ),
          ],
        );
      },
    );
  }
}

class _IntroMuteButton extends StatelessWidget {
  const _IntroMuteButton();

  @override
  Widget build(BuildContext context) {
    final muted = CampusIntroAudio.instance.muted;
    return Material(
      color: C.surface,
      shape: CircleBorder(side: BorderSide(color: C.line)),
      child: IconButton(
        tooltip: muted ? 'Unmute announcement' : 'Mute announcement',
        visualDensity: VisualDensity.compact,
        onPressed: () {
          unawaited(CampusIntroAudio.instance.toggleMute());
        },
        icon: Icon(
          muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
          color: C.brass,
          size: 20,
        ),
      ),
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

class _CollegeChoice {
  const _CollegeChoice({
    required this.name,
    this.detail,
    this.enabled = false,
  });

  final String name;
  final String? detail;
  final bool enabled;
}

const List<_CollegeChoice> _collegeChoices = <_CollegeChoice>[
  _CollegeChoice(
    name: 'GMCS',
    detail: 'Government Medical College Srinagar',
    enabled: true,
  ),
  _CollegeChoice(name: 'SKIMS'),
  _CollegeChoice(name: 'GMC Anantnag'),
  _CollegeChoice(name: 'GMC Baramulla'),
  _CollegeChoice(name: 'GMC Jammu'),
  _CollegeChoice(name: 'GMC Handwara'),
];

/// Personal note shown after the help screen and before college selection.
class DedicationScreen extends StatelessWidget {
  const DedicationScreen({super.key, required this.onNext});
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final prose = body(15.5, height: 1.5);
    final verse = body(15.5, height: 1.5).copyWith(fontStyle: FontStyle.italic);
    return PlainPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Material(
              color: C.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(kRadius),
                side: BorderSide(color: C.line),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Built at 3am for someone who once made pain feel like home.',
                      style: prose,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Every line of code here has a little of you in it...',
                      style: prose,
                    ),
                    const SizedBox(height: 16),
                    Text('You know me, and you don\'t.', style: prose),
                    Text(
                      'You\'ve seen my face, perhaps, but not the place you hold.',
                      style: prose,
                    ),
                    Text(
                      'I\'ve kept it quietly, asking nothing of you.',
                      style: prose,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'You might think of me as devil and I just wanna say...',
                      style: prose,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'gar kabi khalvat Mayassar ho to puch allah se,',
                      style: verse,
                    ),
                    Text(
                      'kissa e Adam ko rangein kargaya kiska lahu...',
                      style: verse,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'u might be busy with your winter holidays and excited for the 3rd year...',
                      style: prose,
                    ),
                    Text('just know.. someone cares..', style: prose),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: onNext,
            child: const Text('Next'),
          ),
        ],
      ),
    );
  }
}

/// Session college picker shown after the startup help screen.
class CollegePickerScreen extends StatelessWidget {
  const CollegePickerScreen({super.key, required this.onSelectGmcs});
  final VoidCallback onSelectGmcs;

  @override
  Widget build(BuildContext context) {
    return PlainPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CHOOSE CAMPUS', style: label()),
          const SizedBox(height: 12),
          Text('Select your college', style: display(40)),
          const SizedBox(height: 20),
          Expanded(
            child: ListView.separated(
              itemCount: _collegeChoices.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final college = _collegeChoices[index];
                return _CollegeCard(
                  college: college,
                  onTap: college.enabled ? onSelectGmcs : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CollegeCard extends StatelessWidget {
  const _CollegeCard({required this.college, required this.onTap});
  final _CollegeChoice college;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Material(
      color: C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: BorderSide(color: C.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kRadius),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(college.name, style: body(16, weight: FontWeight.w600)),
                    if (college.detail != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        college.detail!,
                        style: body(13, color: C.muted, height: 1.35),
                      ),
                    ],
                  ],
                ),
              ),
              if (!college.enabled) ...[
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: C.surface2,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: C.line),
                  ),
                  child: Text(
                    'Coming soon',
                    style: body(11.5, color: C.muted, weight: FontWeight.w600),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (college.enabled) return card;
    return Opacity(opacity: 0.45, child: card);
  }
}
