import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/browser_history.dart';
import '../core/exceptions.dart';
import '../core/theme.dart';
import '../core/utils.dart';
import '../state/app_state.dart';
import '../widgets/campus_widgets.dart';

class BootScreen extends StatelessWidget {
  const BootScreen({super.key, this.error = '', this.onRetry});
  final String error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return PlainPage(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('GMCS', style: display(52, color: C.brass)),
            const SizedBox(height: 10),
            Text('CAMPUS', style: label()),
            const SizedBox(height: 24),
            if (error.isEmpty)
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: C.brass,
                ),
              )
            else ...[
              Text(
                error,
                textAlign: TextAlign.center,
                style: body(14, color: C.danger),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 12),
                TextButton(onPressed: onRetry, child: const Text('Try again')),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return PlainPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Spacer(),
          Text('BEFORE YOU ENTER', style: label()),
          const SizedBox(height: 12),
          Text('House rules', style: display(40)),
          const SizedBox(height: 16),
          Text(
            'GMCS CAMPUS is a student space. There is no tolerance for abuse, harassment, threats, '
            'hate, sexual content involving minors, or anything illegal.\n\n'
            'Anything you post can be reported. Automated spam filters and the owner can mute, '
            'delete content, and ban numbers.\n\n'
            'Your phone number or email is never shown to other students. The owner can see the login '
            'behind a ban, and can see who wrote a confession or a reply.',
            style: body(15, color: C.muted, height: 1.5),
          ),
          const Spacer(),
          FilledButton(
            onPressed: () {
              recordCampusHistoryStep();
              unawaited(c.acceptTerms());
            },
            child: const Text('I agree'),
          ),
        ],
      ),
    );
  }
}

class PhoneScreen extends StatefulWidget {
  const PhoneScreen({super.key});

  @override
  State<PhoneScreen> createState() => _PhoneScreenState();
}

class _PhoneScreenState extends State<PhoneScreen> {
  late final AppController c;
  final TextEditingController _phoneCtl = TextEditingController();
  final TextEditingController _emailCtl = TextEditingController();
  final TextEditingController _passwordCtl = TextEditingController();
  final TextEditingController _confirmCtl = TextEditingController();
  String _error = '';
  bool _busy = false;
  bool _emailMode = false;
  bool _signUp = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    _phoneCtl.text = c.phoneDigits;
  }

  @override
  void dispose() {
    _phoneCtl.dispose();
    _emailCtl.dispose();
    _passwordCtl.dispose();
    _confirmCtl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final digits = _phoneCtl.text.trim();
    if (!validMobile(digits)) {
      setState(() => _error = 'Enter a 10-digit Indian mobile number.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await c.sendOtp(digits);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) _error = err;
    });
  }

  Future<void> _submitEmail() async {
    final email = _emailCtl.text.trim();
    final password = _passwordCtl.text;
    if (!validEmail(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Use a password with at least 6 characters.');
      return;
    }
    if (_signUp && password != _confirmCtl.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await guarded(() async {
      if (_signUp) {
        await c.signUpWithEmail(email, password);
      } else {
        await c.signInWithEmail(email, password);
      }
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) _error = err;
    });
  }

  Widget _modeTab({
    required String labelText,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: _busy
            ? null
            : () {
                onTap();
                setState(() => _error = '');
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? C.brass : C.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? C.brass : C.line),
          ),
          alignment: Alignment.center,
          child: Text(
            labelText,
            style: body(
              14,
              color: selected ? C.brassInk : C.muted,
              weight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PlainPage(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Text('ONE CAMPUS', style: label()),
            const SizedBox(height: 12),
            Text('GMCS CAMPUS', style: display(44)),
            const SizedBox(height: 12),
            Text(
              'Your login stays hidden. You appear as a fake name.',
              style: body(16, color: C.muted, height: 1.4),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                _modeTab(
                  labelText: 'Phone',
                  selected: !_emailMode,
                  onTap: () => setState(() => _emailMode = false),
                ),
                const SizedBox(width: 10),
                _modeTab(
                  labelText: 'Email',
                  selected: _emailMode,
                  onTap: () => setState(() => _emailMode = true),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (!_emailMode) ...[
              TextField(
                controller: _phoneCtl,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                style: body(18),
                decoration: const InputDecoration(
                  labelText: 'Mobile',
                  prefixText: '+91  ',
                ),
                onSubmitted: (_) => _send(),
              ),
              const SizedBox(height: 8),
              Text(
                'Phone OTP needs SMS billing. On the free Spark plan, use Email to sign in right away.',
                style: body(12.5, color: C.muted, height: 1.4),
              ),
            ] else ...[
              TextField(
                controller: _emailCtl,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                autocorrect: false,
                style: body(18),
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passwordCtl,
                obscureText: _obscure,
                autofillHints: [
                  _signUp ? AutofillHints.newPassword : AutofillHints.password,
                ],
                style: body(18),
                decoration: InputDecoration(
                  labelText: 'Password',
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: C.muted,
                    ),
                  ),
                ),
                onSubmitted: (_) => _submitEmail(),
              ),
              if (_signUp) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmCtl,
                  obscureText: _obscure,
                  autofillHints: const [AutofillHints.newPassword],
                  style: body(18),
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                  ),
                  onSubmitted: (_) => _submitEmail(),
                ),
              ],
            ],
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error, style: body(14, color: C.danger)),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : (_emailMode ? _submitEmail : _send),
              child: Text(
                _busy
                    ? (_emailMode
                        ? (_signUp ? 'Creating…' : 'Signing in…')
                        : 'Sending…')
                    : (_emailMode
                        ? (_signUp ? 'Create account' : 'Sign in')
                        : 'Send OTP'),
              ),
            ),
            if (_emailMode)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _signUp = !_signUp;
                          _error = '';
                        }),
                child: Text(
                  _signUp
                      ? 'Already have an account? Sign in'
                      : 'New here? Create an account',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class OtpScreen extends StatefulWidget {
  const OtpScreen({super.key});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  late final AppController c;
  final TextEditingController _ctl = TextEditingController();
  String _error = '';
  bool _busy = false;
  String _lastAutoSubmitted = '';
  int _cooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    _startCooldown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctl.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldown = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldown <= 1) {
        t.cancel();
        setState(() => _cooldown = 0);
      } else {
        setState(() => _cooldown -= 1);
      }
    });
  }

  Future<void> _verify() async {
    final code = _ctl.text.trim();
    if (code.length < 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await guarded(() => c.verifyCode(code));
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) _error = err;
    });
  }

  Future<void> _resend() async {
    if (_cooldown > 0 || _busy) return;
    _startCooldown();
    final err = await c.sendOtp(c.phoneDigits, resend: true);
    if (!mounted) return;
    setState(() => _error = err ?? 'Code sent again.');
  }

  @override
  Widget build(BuildContext context) {
    return PlainPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('Enter the code', style: display(34)),
          const SizedBox(height: 8),
          Text('Sent to +91 ${c.phoneDigits}', style: body(16, color: C.muted)),
          const SizedBox(height: 20),
          TextField(
            controller: _ctl,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            style: body(24).copyWith(letterSpacing: 8),
            decoration: const InputDecoration(labelText: '6-digit OTP'),
            onChanged: (v) {
              if (v.length == 6 && _lastAutoSubmitted != v && !_busy) {
                _lastAutoSubmitted = v;
                _verify();
              }
            },
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                _error,
                style: body(
                  14,
                  color: _error == 'Code sent again.' ? C.muted : C.danger,
                ),
              ),
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _verify,
            child: Text(_busy ? 'Checking…' : 'Verify'),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _cooldown == 0 ? _resend : null,
            child: Text(
              _cooldown == 0 ? 'Resend OTP' : 'Resend OTP (${_cooldown}s)',
            ),
          ),
          TextButton(onPressed: c.goToPhone, child: const Text('Wrong number')),
        ],
      ),
    );
  }
}

class NameScreen extends StatefulWidget {
  const NameScreen({super.key});

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  late final AppController c;
  final TextEditingController _ctl = TextEditingController();
  String _error = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    c = AppScope.read(context);
    _ctl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    final err = await guarded(() async {
      await c.repo.claimName(_ctl.text);
      await c.enter();
    });
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (err != null) _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cleaned = cleanName(_ctl.text);
    final showBad = cleaned == null && _ctl.text.trim().isNotEmpty;
    return PlainPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('GMCS CAMPUS', style: label()),
          const SizedBox(height: 12),
          Text('Pick a fake name', style: display(36)),
          const SizedBox(height: 12),
          Text(
            'Permanent and unique. It shows on chitchats and stranger chats. Confessions stay nameless.',
            style: body(16, color: C.muted, height: 1.45),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _ctl,
            maxLength: 16,
            autocorrect: false,
            textCapitalization: TextCapitalization.words,
            style: body(18),
            decoration: const InputDecoration(
              hintText: 'Night owl',
              counterText: '',
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              showBad
                  ? '3–16 letters, numbers, or spaces. Not a reserved word.'
                  : "You can't change this later.",
              style: body(12, color: showBad ? C.danger : C.muted),
            ),
          ),
          if (_error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error, style: body(14, color: C.danger)),
            ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: (_busy || cleaned == null) ? null : _save,
            child: Text(_busy ? 'Saving…' : 'Enter campus'),
          ),
        ],
      ),
    );
  }
}

class BannedScreen extends StatelessWidget {
  const BannedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context);
    return PlainPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('GMCS CAMPUS', style: label()),
          const SizedBox(height: 12),
          Text('This account is banned.', style: display(34)),
          const SizedBox(height: 12),
          Text(
            'You can log out. The ban stays on this login.',
            style: body(16, color: C.muted, height: 1.45),
          ),
          const SizedBox(height: 20),
          TextButton(onPressed: c.logOut, child: const Text('Log out')),
        ],
      ),
    );
  }
}
