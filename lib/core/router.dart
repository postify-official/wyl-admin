import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/auth_controller.dart';
import '../features/auth/login_page.dart';
import '../features/customers/customer_detail_page.dart';
import '../features/customers/customers_page.dart';
import '../features/dashboard/dashboard_page.dart';
import '../features/drivers/driver_detail_page.dart';
import '../features/drivers/drivers_page.dart';
import '../features/fare/fare_config_page.dart';
import '../features/live_map/live_map_page.dart';
import '../features/rides/ride_detail_page.dart';
import '../features/rides/rides_page.dart';
import '../features/shell/admin_shell.dart';

Page<void> _page(Widget child) => NoTransitionPage<void>(child: child);

GoRouter buildRouter(AuthController auth) {
  return GoRouter(
    initialLocation: '/dashboard',
    refreshListenable: auth,
    // Auth guard: nothing except the login screens is reachable without an
    // admin account.
    redirect: (context, state) {
      final loc = state.matchedLocation;
      switch (auth.status) {
        case AuthStatus.loading:
          return loc == '/loading' ? null : '/loading';
        case AuthStatus.signedOut:
          return loc == '/login' ? null : '/login';
        case AuthStatus.notAdmin:
          return loc == '/denied' ? null : '/denied';
        case AuthStatus.admin:
          if (loc == '/login' || loc == '/loading' || loc == '/denied' || loc == '/') {
            return '/dashboard';
          }
          return null;
      }
    },
    routes: [
      GoRoute(path: '/loading', pageBuilder: (c, s) => _page(const LoadingPage())),
      GoRoute(path: '/login', pageBuilder: (c, s) => _page(LoginPage(auth: auth))),
      GoRoute(path: '/denied', pageBuilder: (c, s) => _page(NotAdminPage(auth: auth))),
      ShellRoute(
        builder: (context, state, child) =>
            AdminShell(location: state.matchedLocation, auth: auth, child: child),
        routes: [
          GoRoute(path: '/dashboard', pageBuilder: (c, s) => _page(const DashboardPage())),
          GoRoute(path: '/map', pageBuilder: (c, s) => _page(const LiveMapPage())),
          GoRoute(
            path: '/rides',
            pageBuilder: (c, s) => _page(RidesPage(initialStatus: s.uri.queryParameters['status'])),
            routes: [
              GoRoute(
                path: ':id',
                pageBuilder: (c, s) => _page(RideDetailPage(id: s.pathParameters['id']!)),
              ),
            ],
          ),
          GoRoute(
            path: '/drivers',
            pageBuilder: (c, s) => _page(DriversPage(initialFilter: s.uri.queryParameters['filter'])),
            routes: [
              GoRoute(
                path: ':id',
                pageBuilder: (c, s) => _page(DriverDetailPage(id: s.pathParameters['id']!)),
              ),
            ],
          ),
          GoRoute(
            path: '/customers',
            pageBuilder: (c, s) => _page(const CustomersPage()),
            routes: [
              GoRoute(
                path: ':id',
                pageBuilder: (c, s) => _page(CustomerDetailPage(id: s.pathParameters['id']!)),
              ),
            ],
          ),
          GoRoute(path: '/fare', pageBuilder: (c, s) => _page(const FareConfigPage())),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(child: Text('Page not found: ${state.uri}')),
    ),
  );
}
