import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../data/models/applicant.dart';
import '../../features/activity/activity_screen.dart';
import '../../features/auth/auth_controller.dart';
import '../../features/auth/login_screen.dart';
import '../../features/customers/customer_detail_screen.dart';
import '../../features/customers/customers_screen.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/drivers/applicant_detail_screen.dart';
import '../../features/drivers/drivers_screen.dart';
import '../../features/drivers/vehicle_detail_screen.dart';
import '../../features/fare/fare_config_screen.dart';
import '../../features/live_map/live_map_screen.dart';
import '../../features/rides/ride_detail_screen.dart';
import '../../features/rides/rides_screen.dart';
import '../../features/shell/admin_shell.dart';
import '../../features/shell/splash_screen.dart';

abstract final class Routes {
  static const splash = '/splash';
  static const login = '/login';
  static const dashboard = '/dashboard';
  static const live = '/live';
  static const rides = '/rides';
  static const drivers = '/drivers';
  static const customers = '/customers';
  static const fare = '/fare';
  static const activity = '/activity';

  static String ride(String id) => '/rides/$id';
  static String applicant(ApplicantKind kind, String id) =>
      '/drivers/${kind.name}/$id';
  static String customer(String id) => '/customers/$id';
  static String vehicle(String fleetId, String id) =>
      '/drivers/vehicles/$fleetId/$id';
}

/// All pages sit behind the auth guard in [redirect]: nobody reaches a page
/// before [AuthController] has confirmed an admin.
GoRouter buildRouter(AuthController auth) {
  Page<void> page(Widget child) => NoTransitionPage<void>(child: child);

  return GoRouter(
    initialLocation: Routes.dashboard,
    refreshListenable: auth,
    redirect: (context, state) {
      final at = state.matchedLocation;
      final onSplash = at == Routes.splash;
      final onLogin = at == Routes.login;

      switch (auth.status) {
        case AuthStatus.loading:
          return onSplash ? null : Routes.splash;
        case AuthStatus.signedOut:
          if (onLogin) return null;
          // Remember the page the admin wanted (deep links on the web).
          final wanted = state.uri.toString();
          final useFrom = !onSplash && wanted != Routes.dashboard;
          return useFrom
              ? '${Routes.login}?from=${Uri.encodeComponent(wanted)}'
              : Routes.login;
        case AuthStatus.authorized:
          if (onLogin || onSplash) {
            final from = state.uri.queryParameters['from'];
            return (from != null && from.startsWith('/'))
                ? from
                : Routes.dashboard;
          }
          return null;
      }
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, __) => const SplashScreen()),
      GoRoute(path: Routes.login, builder: (_, __) => const LoginScreen()),
      ShellRoute(
        builder: (context, state, child) =>
            AdminShell(location: state.uri.path, child: child),
        routes: [
          GoRoute(
            path: Routes.dashboard,
            pageBuilder: (_, __) => page(const DashboardScreen()),
          ),
          GoRoute(
            path: Routes.live,
            pageBuilder: (_, __) => page(const LiveMapScreen()),
          ),
          GoRoute(
            path: Routes.rides,
            pageBuilder: (_, __) => page(const RidesScreen()),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) => RideDetailScreen(
                  key: ValueKey(state.pathParameters['id']),
                  rideId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: Routes.drivers,
            pageBuilder: (_, __) => page(const DriversScreen()),
            routes: [
              GoRoute(
                path: 'vehicles/:fleetId/:id',
                builder: (_, state) => VehicleDetailScreen(
                  key: ValueKey(
                    'veh-${state.pathParameters['fleetId']}-${state.pathParameters['id']}',
                  ),
                  fleetId: state.pathParameters['fleetId']!,
                  vehicleId: state.pathParameters['id']!,
                ),
              ),
              GoRoute(
                path: ':kind/:id',
                builder: (_, state) {
                  final kind = state.pathParameters['kind'] == 'fleet'
                      ? ApplicantKind.fleet
                      : ApplicantKind.driver;
                  final id = state.pathParameters['id']!;
                  return ApplicantDetailScreen(
                    key: ValueKey('${kind.name}-$id'),
                    kind: kind,
                    id: id,
                  );
                },
              ),
            ],
          ),
          GoRoute(
            path: Routes.customers,
            pageBuilder: (_, __) => page(const CustomersScreen()),
            routes: [
              GoRoute(
                path: ':id',
                builder: (_, state) => CustomerDetailScreen(
                  key: ValueKey(state.pathParameters['id']),
                  customerId: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
          GoRoute(
            path: Routes.fare,
            pageBuilder: (_, __) => page(const FareConfigScreen()),
          ),
          GoRoute(
            path: Routes.activity,
            pageBuilder: (_, __) => page(const ActivityScreen()),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Page not found'),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => context.go(Routes.dashboard),
              child: const Text('Go to dashboard'),
            ),
          ],
        ),
      ),
    ),
  );
}
