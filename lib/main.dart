import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _Bootstrap());
}

/// Initialises Firebase, then starts the real app. A missing configuration
/// shows a clear setup message instead of a blank page.
class _Bootstrap extends StatefulWidget {
  const _Bootstrap();

  @override
  State<_Bootstrap> createState() => _BootstrapState();
}

class _BootstrapState extends State<_Bootstrap> {
  late Future<void> _init = _start();

  Future<void> _start() async {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (options.apiKey.startsWith('REPLACE')) {
      throw const _NotConfigured();
    }
    await Firebase.initializeApp(options: options);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _init,
    builder: (context, snap) {
      if (snap.connectionState == ConnectionState.done && !snap.hasError) {
        return const AdminApp();
      }
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: snap.hasError
                    ? _SetupMessage(
                        error: snap.error!,
                        onRetry: () => setState(() => _init = _start()),
                      )
                    : const CircularProgressIndicator(),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _NotConfigured implements Exception {
  const _NotConfigured();
}

class _SetupMessage extends StatelessWidget {
  const _SetupMessage({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final notConfigured = error is _NotConfigured;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          notConfigured
              ? 'Connect Firebase first'
              : 'Could not start the admin panel',
          style: context.tsH1,
        ),
        const SizedBox(height: 12),
        Text(
          notConfigured
              ? 'Run this once inside the project folder, using the same Firebase '
                    'project as the passenger and driver apps:\n\n'
                    '  dart pub global activate flutterfire_cli\n'
                    '  flutterfire configure\n\n'
                    'Then start the app again.'
              : '$error',
          style: context.tsBody,
        ),
        const SizedBox(height: 20),
        FilledButton(onPressed: onRetry, child: const Text('Try again')),
      ],
    );
  }
}
