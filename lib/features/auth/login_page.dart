import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'auth_controller.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.auth});
  final AuthController auth;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate() || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await widget.auth.signIn(_email.text, _password.text);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  Future<void> _forgot() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Enter your email above first, then tap "Forgot password".');
      return;
    }
    try {
      await widget.auth.sendPasswordReset(email);
      if (mounted) showSnack(context, 'Password reset email sent to $email');
    } catch (e) {
      if (mounted) showSnack(context, 'Could not send the email: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: LayoutBuilder(builder: (context, cons) {
        final wide = cons.maxWidth >= 900;
        return Row(
          children: [
            if (wide)
              Expanded(
                flex: 5,
                child: Container(
                  decoration: const BoxDecoration(gradient: Brand.gradient),
                  padding: const EdgeInsets.all(56),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const _Logo(light: true),
                      const SizedBox(height: 48),
                      Text('Run your ride-hailing\nservice from one place.',
                          style: context.text.displaySmall?.copyWith(
                              color: Colors.white, fontWeight: FontWeight.w800, height: 1.15)),
                      const SizedBox(height: 18),
                      Text(
                        'Live trips and drivers, document reviews, customers and pricing for the WYL passenger and driver apps.',
                        style: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 16, height: 1.5),
                      ),
                      const SizedBox(height: 36),
                      for (final t in const [
                        (Icons.map_rounded, 'Real-time map of drivers and trips'),
                        (Icons.verified_user_rounded, 'Approve drivers and review documents'),
                        (Icons.tune_rounded, 'Edit fares and commission instantly'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Row(children: [
                            Icon(t.$1, color: Colors.white.withOpacity(0.9), size: 20),
                            const SizedBox(width: 12),
                            Text(t.$2, style: TextStyle(color: Colors.white.withOpacity(0.9))),
                          ]),
                        ),
                    ],
                  ),
                ),
              ),
            Expanded(
              flex: 4,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: Form(
                      key: _form,
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!wide) ...[const _Logo(), const SizedBox(height: 32)],
                            Text('Welcome back',
                                style: context.text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 6),
                            Text('Sign in with your admin account.',
                                style: TextStyle(color: context.c.muted)),
                            const SizedBox(height: 28),
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                prefixIcon: Icon(Icons.mail_outline_rounded),
                              ),
                              validator: (v) =>
                                  (v ?? '').contains('@') ? null : 'Enter a valid email',
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _password,
                              obscureText: _obscure,
                              autofillHints: const [AutofillHints.password],
                              onFieldSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  icon: Icon(_obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined),
                                  onPressed: () => setState(() => _obscure = !_obscure),
                                ),
                              ),
                              validator: (v) =>
                                  (v ?? '').isEmpty ? 'Enter your password' : null,
                            ),
                            if (_error != null) ...[
                              const SizedBox(height: 16),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Brand.danger.withOpacity(0.10),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(children: [
                                  const Icon(Icons.error_outline_rounded, color: Brand.danger, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(_error!, style: const TextStyle(color: Brand.danger))),
                                ]),
                              ),
                            ],
                            const SizedBox(height: 22),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                onPressed: _busy ? null : _submit,
                                child: _busy
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                                    : const Text('Sign in'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(onPressed: _forgot, child: const Text('Forgot password?')),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({this.light = false});
  final bool light;

  @override
  Widget build(BuildContext context) {
    final fg = light ? Colors.white : context.c.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            gradient: light ? null : Brand.gradient,
            color: light ? Colors.white.withOpacity(0.16) : null,
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(Icons.local_taxi_rounded, color: Colors.white, size: 22),
        ),
        const SizedBox(width: 12),
        Text('WYL Admin',
            style: TextStyle(color: fg, fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.2)),
      ],
    );
  }
}

/// Shown when the account signed in but is not in the `admins` collection.
class NotAdminPage extends StatelessWidget {
  const NotAdminPage({super.key, required this.auth});
  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    final uid = auth.user?.uid ?? '';
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Panel(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.admin_panel_settings_outlined, size: 40, color: Brand.warning),
                  const SizedBox(height: 14),
                  Text('This account is not an admin yet',
                      style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  Text(
                    auth.checkError != null
                        ? 'The admin check failed (${auth.checkError}). Check your Firestore rules and database name.'
                        : 'Signed in as ${auth.user?.email ?? 'unknown'}. To give this account access, open the Firebase console, go to Firestore > admins and add a document with this ID (any field, e.g. role: "admin"):',
                    style: TextStyle(color: context.c.muted, height: 1.45),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.c.surfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(children: [
                      Expanded(child: SelectableText(uid, style: const TextStyle(fontFamily: 'monospace'))),
                      IconButton(
                        tooltip: 'Copy',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: uid));
                          showSnack(context, 'User ID copied');
                        },
                      ),
                    ]),
                  ),
                  const SizedBox(height: 22),
                  Row(children: [
                    FilledButton(onPressed: auth.recheck, child: const Text('Check again')),
                    const SizedBox(width: 12),
                    OutlinedButton(onPressed: auth.signOut, child: const Text('Sign out')),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LoadingPage extends StatelessWidget {
  const LoadingPage({super.key});
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
