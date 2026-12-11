import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../core/format.dart';
import '../../core/polyline.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../widgets/common.dart';
import '../../widgets/route_map.dart';

enum _Tab { drivers, trips }

class LiveMapPage extends ConsumerStatefulWidget {
  const LiveMapPage({super.key});

  @override
  ConsumerState<LiveMapPage> createState() => _LiveMapPageState();
}

class _LiveMapPageState extends ConsumerState<LiveMapPage> {
  final _map = MapController();
  bool _ready = false;
  bool _fitted = false;
  bool _showStale = false;
  _Tab _tab = _Tab.drivers;
  String _query = '';
  String? _driverId;
  String? _rideId;

  void _moveTo(LatLng p, {double zoom = 15}) {
    if (!_ready) return;
    _map.move(p, zoom);
  }

  void _fit(List<LatLng> pts, {double maxZoom = 15}) {
    if (!_ready || pts.isEmpty) return;
    if (pts.length == 1) {
      _map.move(pts.first, maxZoom);
      return;
    }
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(pts),
      padding: const EdgeInsets.all(80),
      maxZoom: maxZoom,
    ));
  }

  void _clear() => setState(() {
        _driverId = null;
        _rideId = null;
      });

  @override
  Widget build(BuildContext context) {
    final locations = ref.watch(driverLocationsProvider).valueOrNull ?? const <DriverLocation>[];
    final rides = ref.watch(activeRidesProvider).valueOrNull ?? const <AdminRide>[];
    final names = ref.watch(driverNamesProvider);

    final live = locations.where((l) => l.isActive).toList();
    final stale = locations.where((l) => !l.isActive).toList();
    final shownDrivers = [...live, if (_showStale) ...stale];

    AdminRide? rideOfDriver(String driverId) {
      for (final r in rides) {
        if (r.driverId == driverId) return r;
      }
      return null;
    }

    // Ride shown with its route: the selected one, or the one of the selected driver.
    AdminRide? focusRide;
    if (_rideId != null) {
      for (final r in rides) {
        if (r.id == _rideId) focusRide = r;
      }
    } else if (_driverId != null) {
      focusRide = rideOfDriver(_driverId!);
    }
    final List<LatLng> route = (focusRide == null || focusRide.polyline.isEmpty)
        ? const <LatLng>[]
        : decodePolyline(focusRide.polyline);

    // Fit once, as soon as the first drivers are known.
    if (_ready && !_fitted && live.isNotEmpty) {
      _fitted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit(live.map((d) => d.point).toList(), maxZoom: 13));
    }

    final waiting = rides.where((r) => r.status == RideStatus.searching && r.pickup.point != null).toList();

    final mapWidget = Stack(children: [
      FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: kOsloCenter,
          initialZoom: 11,
          minZoom: 3,
          onMapReady: () => setState(() => _ready = true),
          onTap: (_, __) => _clear(),
        ),
        children: [
          TileLayer(urlTemplate: kTileUrl, userAgentPackageName: kTileUserAgent),
          if (route.length > 1)
            PolylineLayer(polylines: [Polyline(points: route, strokeWidth: 5, color: Brand.primary)]),
          MarkerLayer(markers: [
            // Passengers still waiting for a driver.
            for (final r in waiting)
              Marker(
                point: r.pickup.point!,
                width: 36,
                height: 36,
                child: GestureDetector(
                  onTap: () => setState(() {
                    _tab = _Tab.trips;
                    _rideId = r.id;
                    _driverId = null;
                  }),
                  child: Tooltip(
                    message: '${r.passengerName.isEmpty ? 'Passenger' : r.passengerName} is waiting',
                    child: const MapPin(color: Brand.sky, icon: Icons.person_pin_circle_rounded, size: 36),
                  ),
                ),
              ),
            if (focusRide?.pickup.point != null)
              Marker(point: focusRide!.pickup.point!, width: 34, height: 34, child: const MapPin(color: Brand.success, icon: Icons.trip_origin_rounded)),
            if (focusRide?.dropoff.point != null)
              Marker(point: focusRide!.dropoff.point!, width: 34, height: 34, child: const MapPin(color: Brand.danger, icon: Icons.flag_rounded)),
            for (final d in shownDrivers)
              Marker(
                point: d.point,
                width: 50,
                height: 50,
                child: GestureDetector(
                  onTap: () => setState(() {
                    _tab = _Tab.drivers;
                    _driverId = d.id;
                    _rideId = null;
                  }),
                  child: Tooltip(
                    message: names[d.id]?.fullName ?? 'Driver ${shortId(d.id)}',
                    child: CarMarker(
                      color: !d.isActive ? const Color(0xFF8D9BB5) : (d.busy ? Brand.warning : Brand.success),
                      heading: d.heading,
                      selected: d.id == _driverId,
                    ),
                  ),
                ),
              ),
          ]),
          const RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')]),
        ],
      ),
      Positioned(
        left: 14,
        top: 14,
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          _MapChip(icon: Icons.circle, color: Brand.success, label: 'Available'),
          _MapChip(icon: Icons.circle, color: Brand.warning, label: 'On a trip'),
          _MapChip(icon: Icons.circle, color: Brand.sky, label: 'Waiting passenger'),
        ]),
      ),
      Positioned(
        right: 14,
        top: 14,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40), backgroundColor: context.c.surface, foregroundColor: context.c.ink),
            onPressed: () => _fit([...live.map((d) => d.point), ...waiting.map((r) => r.pickup.point!)], maxZoom: 14),
            icon: const Icon(Icons.fit_screen_rounded, size: 18),
            label: const Text('Fit all'),
          ),
          const SizedBox(height: 8),
          FilterChip(
            backgroundColor: context.c.surface,
            label: Text('Show stale (${stale.length})'),
            selected: _showStale,
            onSelected: (v) => setState(() => _showStale = v),
          ),
        ]),
      ),
    ]);

    final panel = _SidePanel(
      tab: _tab,
      onTab: (t) => setState(() => _tab = t),
      query: _query,
      onQuery: (q) => setState(() => _query = q),
      drivers: live,
      rides: rides,
      names: names,
      selectedDriver: _driverId,
      selectedRide: _rideId,
      rideOfDriver: rideOfDriver,
      onDriver: (d) {
        setState(() {
          _driverId = d.id;
          _rideId = null;
        });
        _moveTo(d.point);
      },
      onRide: (r) {
        setState(() {
          _rideId = r.id;
          _driverId = null;
        });
        final pts = [if (r.pickup.point != null) r.pickup.point!, if (r.dropoff.point != null) r.dropoff.point!];
        _fit(pts, maxZoom: 15);
      },
    );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(builder: (context, cons) {
        final mapBox = ClipRRect(borderRadius: BorderRadius.circular(14), child: mapWidget);
        if (cons.maxWidth >= 1000) {
          return Row(children: [
            Expanded(child: mapBox),
            const SizedBox(width: 16),
            SizedBox(width: 380, child: panel),
          ]);
        }
        return Column(children: [
          Expanded(flex: 5, child: mapBox),
          const SizedBox(height: 12),
          Expanded(flex: 4, child: panel),
        ]);
      }),
    );
  }
}

class _MapChip extends StatelessWidget {
  const _MapChip({required this.icon, required this.color, required this.label});
  final IconData icon;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: context.c.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.tab,
    required this.onTab,
    required this.query,
    required this.onQuery,
    required this.drivers,
    required this.rides,
    required this.names,
    required this.selectedDriver,
    required this.selectedRide,
    required this.rideOfDriver,
    required this.onDriver,
    required this.onRide,
  });

  final _Tab tab;
  final ValueChanged<_Tab> onTab;
  final String query;
  final ValueChanged<String> onQuery;
  final List<DriverLocation> drivers;
  final List<AdminRide> rides;
  final Map<String, DriverApp> names;
  final String? selectedDriver;
  final String? selectedRide;
  final AdminRide? Function(String driverId) rideOfDriver;
  final ValueChanged<DriverLocation> onDriver;
  final ValueChanged<AdminRide> onRide;

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toLowerCase();
    final driverRows = drivers.where((d) {
      if (q.isEmpty) return true;
      final n = names[d.id];
      return [n?.fullName ?? '', n?.vehicleSummary ?? '', d.id].any((s) => s.toLowerCase().contains(q));
    }).toList()
      ..sort((a, b) => (names[a.id]?.fullName ?? a.id).compareTo(names[b.id]?.fullName ?? b.id));
    final rideRows = rides.where((r) {
      if (q.isEmpty) return true;
      return [r.passengerName, r.driverName ?? '', r.pickup.address, r.dropoff.address, r.id]
          .any((s) => s.toLowerCase().contains(q));
    }).toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000)));

    final busy = drivers.where((d) => d.busy).length;

    return Container(
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.c.border),
      ),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              _Count('${drivers.length}', 'online', Brand.success),
              const SizedBox(width: 22),
              _Count('$busy', 'on a trip', Brand.warning),
              const SizedBox(width: 22),
              _Count('${rides.length}', 'live rides', Brand.sky),
            ]),
            const SizedBox(height: 14),
            ChoiceBar<_Tab>(
              options: [
                (_Tab.drivers, 'Drivers (${drivers.length})'),
                (_Tab.trips, 'Trips (${rides.length})'),
              ],
              selected: tab,
              onSelected: onTab,
            ),
            const SizedBox(height: 12),
            SearchField(hint: tab == _Tab.drivers ? 'Search driver or plate' : 'Search passenger, driver, address', onChanged: onQuery, width: 600),
          ]),
        ),
        Divider(height: 1, color: context.c.border),
        Expanded(
          child: tab == _Tab.drivers
              ? (driverRows.isEmpty
                  ? const EmptyState(icon: Icons.directions_car_outlined, title: 'No drivers online', message: 'Drivers appear here when they go online in the driver app.')
                  : ListView.separated(
                      itemCount: driverRows.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: context.c.border),
                      itemBuilder: (context, i) {
                        final d = driverRows[i];
                        final app = names[d.id];
                        final ride = rideOfDriver(d.id);
                        final selected = d.id == selectedDriver;
                        return Material(
                          color: selected ? Brand.primary.withOpacity(0.08) : Colors.transparent,
                          child: InkWell(
                            onTap: () => onDriver(d),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Avatar(initials: app?.initials ?? 'D', url: app?.photoUrl ?? '', radius: 18),
                                  const SizedBox(width: 12),
                                  Expanded(child: TwoLine(app?.fullName ?? 'Driver ${shortId(d.id)}', app?.vehicleSummary ?? '')),
                                  StatusChip(d.busy ? 'On a trip' : 'Available', d.busy ? Brand.warning : Brand.success, dense: true),
                                ]),
                                if (selected) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    'Updated ${timeAgo(d.updatedAt)} · ${(d.speed * 3.6).round()} km/h · ${d.categories.isEmpty ? 'all categories' : d.categories.map(capitalize).join(', ')}',
                                    style: TextStyle(color: context.c.muted, fontSize: 12.5),
                                  ),
                                  if (ride != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text('Trip: ${ride.pickup.address} → ${ride.dropoff.address}', style: const TextStyle(fontSize: 12.5)),
                                    ),
                                  const SizedBox(height: 10),
                                  Wrap(spacing: 8, children: [
                                    OutlinedButton(
                                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
                                      onPressed: () => context.go('/drivers/${d.id}'),
                                      child: const Text('Driver profile'),
                                    ),
                                    if (ride != null)
                                      OutlinedButton(
                                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
                                        onPressed: () => context.go('/rides/${ride.id}'),
                                        child: const Text('Open ride'),
                                      ),
                                  ]),
                                ],
                              ]),
                            ),
                          ),
                        );
                      },
                    ))
              : (rideRows.isEmpty
                  ? const EmptyState(icon: Icons.local_taxi_outlined, title: 'No live rides', message: 'Requested and ongoing trips appear here in real time.')
                  : ListView.separated(
                      itemCount: rideRows.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: context.c.border),
                      itemBuilder: (context, i) {
                        final r = rideRows[i];
                        final selected = r.id == selectedRide;
                        return Material(
                          color: selected ? Brand.primary.withOpacity(0.08) : Colors.transparent,
                          child: InkWell(
                            onTap: () => onRide(r),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  Expanded(child: TwoLine(r.passengerName.isEmpty ? 'Passenger' : r.passengerName, '#${shortId(r.id)} · ${timeAgo(r.createdAt)}')),
                                  StatusChip(r.status.label, r.status.color, dense: true),
                                ]),
                                const SizedBox(height: 8),
                                Text('${r.pickup.address}\n→ ${r.dropoff.address}', maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.35)),
                                const SizedBox(height: 6),
                                Text('${r.driverName ?? 'No driver yet'} · ${capitalize(r.category)} · ${fmtMoney(r.fare, r.currency)}',
                                    style: TextStyle(color: context.c.muted, fontSize: 12.5)),
                                if (selected) ...[
                                  const SizedBox(height: 10),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
                                    onPressed: () => context.go('/rides/${r.id}'),
                                    child: const Text('Open ride'),
                                  ),
                                ],
                              ]),
                            ),
                          ),
                        );
                      },
                    )),
        ),
      ]),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.value, this.label, this.color);
  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
        Text(label, style: TextStyle(color: context.c.muted, fontSize: 12)),
      ]);
}
