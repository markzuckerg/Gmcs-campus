import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../services/privacy_lock_service.dart';

/// ----------------------------------------------------------------------------
/// GMCS CAMPUS v5.0 — Biometric Gate, PIN Pad & Anatomy Flashcards Decoy UI
/// Wraps the root app scaffold so Privacy Lock + Quick-Hide Panic work globally.
/// ----------------------------------------------------------------------------
class PrivacyShieldGate extends StatelessWidget {
  const PrivacyShieldGate({
    super.key,
    required this.lockService,
    required this.child,
  });

  final PrivacyLockService lockService;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: lockService,
      builder: (context, _) {
        if (lockService.decoyActive) {
          return _AnatomyDecoyScreen(
            onTripleTapExit: lockService.exitDecoyDisguise,
          );
        }
        if (lockService.isLocked) {
          return _PinLockScreen(lockService: lockService);
        }
        return child;
      },
    );
  }
}

class _PinLockScreen extends StatefulWidget {
  const _PinLockScreen({required this.lockService});
  final PrivacyLockService lockService;

  @override
  State<_PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<_PinLockScreen> {
  String _digits = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.lockService.authenticateWithBiometrics();
    });
  }

  void _tapDigit(String d) {
    if (_digits.length >= 4) return;
    HapticFeedback.lightImpact();
    setState(() {
      _digits += d;
      _error = null;
    });
    if (_digits.length == 4) {
      final result = widget.lockService.verifyPin(_digits);
      if (result == PinCheckOutcome.invalid) {
        HapticFeedback.heavyImpact();
        setState(() {
          _digits = '';
          _error = 'Incorrect PIN. Try again.';
        });
      }
    }
  }

  void _backspace() {
    if (_digits.isEmpty) return;
    setState(() => _digits = _digits.substring(0, _digits.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: Column(
            children: [
              const Spacer(),
              Icon(Icons.lock_outline_rounded, color: C.brass, size: 42),
              const SizedBox(height: 14),
              Text('GMCS CAMPUS', style: display(30)),
              const SizedBox(height: 6),
              Text('Enter your 4-digit privacy PIN',
                  style: body(14, color: C.muted),),
              const SizedBox(height: 26),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(4, (idx) {
                  final filled = idx < _digits.length;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? C.brass : Colors.transparent,
                      border: Border.all(
                        color: filled ? C.brass : C.line,
                        width: 2,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 20,
                child: _error != null
                    ? Text(_error!, style: body(13, color: C.danger))
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 20),
              _buildKeypad(),
              const Spacer(),
              if (widget.lockService.biometricEnabled)
                TextButton.icon(
                  onPressed: widget.lockService.authenticateWithBiometrics,
                  icon: Icon(Icons.fingerprint, color: C.brass),
                  label: Text('Use Biometrics', style: body(14, color: C.brass)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeypad() {
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', '<'],
    ];
    return Column(
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: row.map((key) {
              if (key.isEmpty) return const SizedBox(width: 72, height: 72);
              return InkWell(
                borderRadius: BorderRadius.circular(36),
                onTap: () => key == '<' ? _backspace() : _tapDigit(key),
                child: Container(
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: C.surface,
                    border: Border.all(color: C.line),
                  ),
                  child: key == '<'
                      ? Icon(Icons.backspace_outlined, color: C.muted, size: 22)
                      : Text(key, style: display(26, color: C.fg)),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}

/// Realistic Anatomy Flashcards disguise shown during Quick-Hide Panic or Decoy PIN.
class _AnatomyDecoyScreen extends StatefulWidget {
  const _AnatomyDecoyScreen({required this.onTripleTapExit});
  final VoidCallback onTripleTapExit;

  @override
  State<_AnatomyDecoyScreen> createState() => _AnatomyDecoyScreenState();
}

class _AnatomyDecoyScreenState extends State<_AnatomyDecoyScreen> {
  int _idx = 0;
  bool _showAnswer = false;
  int _secretTaps = 0;

  static const _cards = [
    (
      q: 'Brachial Plexus: Which nerve arises from the posterior cord and innervates the deltoid?',
      a: 'Axillary nerve (C5–C6). Also supplies teres minor and regimental badge skin.'
    ),
    (
      q: 'Cranial Nerves: Which foramen transmits the Mandibular division (V3) of the trigeminal nerve?',
      a: 'Foramen Ovale in the greater wing of the sphenoid bone.'
    ),
    (
      q: 'Histology: Which stain best highlights elastic fibers in large arteries?',
      a: 'Verhoeff-Van Gieson or Orcein stain.'
    ),
  ];

  void _handleSecretTap() {
    _secretTaps++;
    if (_secretTaps >= 3) {
      _secretTaps = 0;
      widget.onTripleTapExit();
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = _cards[_idx];
    return Scaffold(
      backgroundColor: const Color(0xFFF7F4EE),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F4EE),
        elevation: 0,
        title: GestureDetector(
          onTap: _handleSecretTap,
          child: const Text(
            'MBBS Quick Revision',
            style: TextStyle(
              color: Color(0xFF1C1A16),
              fontWeight: FontWeight.w700,
              fontSize: 20,
            ),
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Card ${_idx + 1} of ${_cards.length} • Anatomy',
              style: const TextStyle(color: Color(0xFF6B6559), fontSize: 13),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _showAnswer = !_showAnswer),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: const Color(0xFFDCD5C7)),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _showAnswer ? card.a : card.q,
                        style: const TextStyle(
                          color: Color(0xFF1C1A16),
                          fontSize: 20,
                          height: 1.4,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 18),
                      Text(
                        _showAnswer ? 'Tap to hide answer' : 'Tap to reveal answer',
                        style: const TextStyle(
                          color: Color(0xFFB8791E),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _idx = (_idx + 1) % _cards.length;
                  _showAnswer = false;
                });
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1C1A16),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: const Text('Next Flashcard'),
            ),
          ],
        ),
      ),
    );
  }
}
