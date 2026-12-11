import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/dialogs.dart';
import '../../shared/widgets/fields.dart';
import '../shell/brand_mark.dart';
import 'auth_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _remember = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    context.read<AuthController>().signIn(
      _email.text,
      _password.text,
      remember: _remember,
    );
  }

  Future<void> _forgot() async {
    final auth = context.read<AuthController>();
    final email = await askReason(
      context,
      title: 'Reset password',
      message: 'We will email a reset link to your admin address.',
      confirmLabel: 'Send link',
      hint: 'you@company.com',
      destructive: false,
      initial: _email.text.trim(),
    );
    if (email == null || !mounted) return;
    final error = await auth.sendPasswordReset(email);
    if (!mounted) return;
    showToast(
      context,
      error ??
          'If that address belongs to an admin, a reset link is on its way.',
      error: error != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, cons) {
            final wide = cons.maxWidth >= 900;
            final form = _FormCard(
              formKey: _form,
              email: _email,
              password: _password,
              hidden: _hidden,
              onToggleHidden: () => setState(() => _hidden = !_hidden),
              onSubmit: _submit,
              onForgot: _forgot,
              remember: _remember,
              onRemember: (v) => setState(() => _remember = v),
              busy: auth.busy,
              notice: auth.notice,
            );
            if (!wide) {
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: form,
                  ),
                ),
              );
            }
            return Row(
              children: [
                const Expanded(flex: 5, child: _BrandPanel()),
                Expanded(
                  flex: 4,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(40),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: form,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FormCard extends StatelessWidget {
  const _FormCard({
    required this.formKey,
    required this.email,
    required this.password,
    required this.hidden,
    required this.onToggleHidden,
    required this.onSubmit,
    required this.onForgot,
    required this.remember,
    required this.onRemember,
    required this.busy,
    required this.notice,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController email;
  final TextEditingController password;
  final bool hidden;
  final VoidCallback onToggleHidden;
  final VoidCallback onSubmit;
  final VoidCallback onForgot;
  final bool remember;
  final ValueChanged<bool> onRemember;
  final bool busy;
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Form(
      key: formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: BrandMark(size: 44),
            ),
            const SizedBox(height: 22),
            Text('Sign in', style: context.tsH1.copyWith(fontSize: 28)),
            const SizedBox(height: 6),
            Text(
              'Use your WYL admin account.',
              style: context.tsSmall.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 26),
            if (notice != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.badBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.bad.tint(0.35)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded, size: 18, color: c.bad),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        notice!,
                        style: context.tsBody.copyWith(color: c.bad),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            AppTextField(
              controller: email,
              label: 'Email',
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [
                AutofillHints.username,
                AutofillHints.email,
              ],
              autofocus: true,
              validator: (v) => (v == null || !v.contains('@'))
                  ? 'Enter your email address.'
                  : null,
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: password,
              label: 'Password',
              obscure: hidden,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => onSubmit(),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Enter your password.' : null,
              suffix: IconButton(
                tooltip: hidden ? 'Show password' : 'Hide password',
                icon: Icon(
                  hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
                onPressed: onToggleHidden,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (kIsWeb) ...[
                  Checkbox(
                    value: remember,
                    onChanged: busy ? null : (v) => onRemember(v ?? false),
                  ),
                  Flexible(
                    child: GestureDetector(
                      onTap: busy ? null : () => onRemember(!remember),
                      child: Text('Remember me', style: context.tsBody),
                    ),
                  ),
                ],
                const Spacer(),
                TextButton(
                  onPressed: busy ? null : onForgot,
                  child: const Text('Forgot password?'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: busy ? null : onSubmit,
                child: busy
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: c.onPrimary,
                        ),
                      )
                    : const Text(
                        'Sign in',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Navy panel with an abstract route: pickup, a winding road, drop-off.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0B2942),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _RoutePainter())),
          Padding(
            padding: const EdgeInsets.all(48),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandMark(size: 40, onDark: true),
                const Spacer(),
                const Text(
                  'Every ride,\nevery driver,\none console.',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -1.2,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '${AppConfig.appName} is for the operations team: approve drivers, '
                  'follow trips live and tune prices.',
                  style: const TextStyle(
                    color: Color(0xFF9DB2C7),
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.12, h * 0.78)
      ..cubicTo(w * 0.40, h * 0.92, w * 0.38, h * 0.52, w * 0.62, h * 0.58)
      ..cubicTo(w * 0.86, h * 0.64, w * 0.70, h * 0.22, w * 0.90, h * 0.16);

    final glow = Paint()
      ..color = const Color(0xFF1A4A73)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;
    final line = Paint()
      ..color = const Color(0xFF2FD6BE)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, glow);
    canvas.drawPath(path, line);

    final metrics = path.computeMetrics().first;
    void dot(double t, Color fill) {
      final p = metrics.getTangentForOffset(metrics.length * t)!.position;
      canvas.drawCircle(p, 11, Paint()..color = const Color(0xFF0B2942));
      canvas.drawCircle(p, 8, Paint()..color = fill);
    }

    dot(0.0, Colors.white);
    dot(1.0, const Color(0xFF2FD6BE));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
