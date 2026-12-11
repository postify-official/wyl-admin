import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_controller.dart';
import '../../data/models/applicant.dart';
import '../../data/repositories/driver_repository.dart';
import '../../data/repositories/vehicle_repository.dart';
import '../auth/auth_controller.dart';
import 'brand_mark.dart';

class _NavItem {
  const _NavItem(this.label, this.icon, this.path);
  final String label;
  final IconData icon;
  final String path;
}

const _items = <_NavItem>[
  _NavItem('Dashboard', Icons.space_dashboard_outlined, Routes.dashboard),
  _NavItem('Live map', Icons.sensors_rounded, Routes.live),
  _NavItem('Rides', Icons.local_taxi_outlined, Routes.rides),
  _NavItem('Drivers', Icons.badge_outlined, Routes.drivers),
  _NavItem('Customers', Icons.people_outline_rounded, Routes.customers),
  _NavItem('Fare settings', Icons.payments_outlined, Routes.fare),
  _NavItem('Activity log', Icons.history_rounded, Routes.activity),
];

bool _isSelected(String location, String path) =>
    location == path || location.startsWith('$path/');

/// Sidebar on wide screens, drawer on narrow ones.
class AdminShell extends StatelessWidget {
  const AdminShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return LayoutBuilder(
      builder: (context, cons) {
        final wide = cons.maxWidth >= 960;
        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                SizedBox(width: 248, child: _Sidebar(location: location)),
                Expanded(child: child),
              ],
            ),
          );
        }
        final current = _items.firstWhere(
          (i) => _isSelected(location, i.path),
          orElse: () => _items.first,
        );
        return Scaffold(
          appBar: AppBar(
            backgroundColor: c.sidebar,
            foregroundColor: c.onSidebar,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: Text(
              current.label,
              style: TextStyle(
                color: c.onSidebar,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          drawer: Drawer(
            backgroundColor: c.sidebar,
            shape: const RoundedRectangleBorder(),
            child: _Sidebar(location: location, inDrawer: true),
          ),
          body: child,
        );
      },
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.location, this.inDrawer = false});

  final String location;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final auth = context.watch<AuthController>();
    final admin = auth.admin;
    return Container(
      color: c.sidebar,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
              child: Row(
                children: [
                  const BrandMark(size: 34, onDark: true),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppConfig.appName,
                        style: TextStyle(
                          color: c.onSidebar,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                      Text(
                        'Operations console',
                        style: TextStyle(color: c.onSidebarMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final item in _items)
                    _NavTile(
                      item: item,
                      selected: _isSelected(location, item.path),
                      inDrawer: inDrawer,
                      badge: item.path == Routes.drivers
                          ? const _PendingBadge()
                          : null,
                    ),
                ],
              ),
            ),
            Divider(color: c.onSidebarMuted.tint(0.25)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          admin?.displayName ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.onSidebar,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          admin?.email ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.onSidebarMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.isDark ? 'Light theme' : 'Dark theme',
                    onPressed: () => context.read<ThemeController>().toggle(
                      Theme.of(context).brightness,
                    ),
                    icon: Icon(
                      context.isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      color: c.onSidebarMuted,
                      size: 20,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sign out',
                    onPressed: () => context.read<AuthController>().signOut(),
                    icon: Icon(
                      Icons.logout_rounded,
                      color: c.onSidebarMuted,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                AppConfig.useOsloTime
                    ? 'Times are shown in Norwegian time (CET/CEST).'
                    : 'Times are shown in your local time.',
                style: TextStyle(
                  color: c.onSidebarMuted.tint(0.8),
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.item,
    required this.selected,
    required this.inDrawer,
    this.badge,
  });

  final _NavItem item;
  final bool selected;
  final bool inDrawer;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? c.sidebarActive : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: c.sidebarActive.tint(0.6),
          onTap: () {
            if (inDrawer) Navigator.of(context).pop();
            context.go(item.path);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            child: Row(
              children: [
                Icon(
                  item.icon,
                  size: 20,
                  color: selected ? c.onSidebar : c.onSidebarMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    item.label,
                    style: TextStyle(
                      color: selected ? c.onSidebar : c.onSidebarMuted,
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (badge != null) badge!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Amber count of drivers and fleet owners that wait for a decision.
class _PendingBadge extends StatefulWidget {
  const _PendingBadge();

  @override
  State<_PendingBadge> createState() => _PendingBadgeState();
}

class _PendingBadgeState extends State<_PendingBadge> {
  final _subs = <StreamSubscription<int>>[];
  int _drivers = 0;
  int _fleets = 0;
  int _vehicles = 0;

  @override
  void initState() {
    super.initState();
    final repo = context.read<DriverRepository>();
    _subs.add(
      repo
          .watchPendingCount(ApplicantKind.driver)
          .listen(
            (n) => mounted ? setState(() => _drivers = n) : null,
            onError: (_) {},
          ),
    );
    _subs.add(
      repo
          .watchPendingCount(ApplicantKind.fleet)
          .listen(
            (n) => mounted ? setState(() => _fleets = n) : null,
            onError: (_) {},
          ),
    );
    _subs.add(
      context.read<VehicleRepository>().watchPendingCount().listen(
        (n) => mounted ? setState(() => _vehicles = n) : null,
        onError: (_) {},
      ),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = _drivers + _fleets + _vehicles;
    if (total == 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFF0B04A),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        '$total',
        style: const TextStyle(
          color: Color(0xFF2A1A00),
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
