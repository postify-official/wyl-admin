import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'data/firestore_db.dart';
import 'data/repositories/audit_repository.dart';
import 'data/repositories/config_repository.dart';
import 'data/repositories/customer_repository.dart';
import 'data/repositories/driver_repository.dart';
import 'data/repositories/live_repository.dart';
import 'data/repositories/vehicle_repository.dart';
import 'data/repositories/ride_repository.dart';
import 'features/auth/auth_controller.dart';

/// Wires the repositories and the router. Firebase must be initialised first.
class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    final db = appFirestore;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeController()),
        ChangeNotifierProvider(
          create: (_) => AuthController(FirebaseAuth.instance, db),
        ),
        Provider<RideRepository>(
          create: (ctx) =>
              RideRepository(db, () => ctx.read<AuthController>().currentAdmin),
        ),
        Provider<DriverRepository>(
          create: (ctx) => DriverRepository(
            db,
            () => ctx.read<AuthController>().currentAdmin,
          ),
        ),
        Provider<CustomerRepository>(
          create: (ctx) => CustomerRepository(
            db,
            () => ctx.read<AuthController>().currentAdmin,
          ),
        ),
        Provider<ConfigRepository>(
          create: (ctx) => ConfigRepository(
            db,
            () => ctx.read<AuthController>().currentAdmin,
          ),
        ),
        Provider<VehicleRepository>(
          create: (ctx) => VehicleRepository(
            db,
            () => ctx.read<AuthController>().currentAdmin,
          ),
        ),
        Provider<LiveRepository>(create: (_) => LiveRepository(db)),
        Provider<AuditRepository>(create: (_) => AuditRepository(db)),
      ],
      child: const _RouterHost(),
    );
  }
}

class _RouterHost extends StatefulWidget {
  const _RouterHost();

  @override
  State<_RouterHost> createState() => _RouterHostState();
}

class _RouterHostState extends State<_RouterHost> {
  late final GoRouter _router = buildRouter(context.read<AuthController>());

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: theme.mode,
      routerConfig: _router,
    );
  }
}
