import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/config/app_config.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/format.dart';
import '../../core/utils/polyline.dart';
import '../../data/models/applicant.dart';
import '../../data/models/fare_config.dart';
import '../../data/models/live_driver.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/driver_repository.dart';
import '../../data/repositories/live_repository.dart';
import '../../data/repositories/ride_repository.dart';
import '../../shared/widgets/avatar.dart';
import '../../shared/widgets/fields.dart';
import '../../shared/widgets/map_parts.dart';
import '../../shared/widgets/page_scaffold.dart';
import '../../shared/widgets/states.dart';
import '../../shared/widgets/status_chip.dart';

/// Real-time view: every online driver and every ride that is running.
/// Data comes from Firestore snapshot listeners, so positions move as soon as
/// the driver app writes them (about every 5 seconds).
class LiveMapScreen extends StatefulWidget {
  const LiveMapScreen({super.key});

  @override
  State<LiveMapScreen> createState() => _LiveMapScreenState();
}

class _LiveMapScreenState extends State<LiveMapScreen> {
  final _map = MapController();
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _tick;

  List<LiveDriver> _drivers = const [];
  List<Ride> _rides = const [];
  Map<String, Applicant> _people = const {};
  bool _driversLoaded = false;
  bool _ridesLoaded = false;
  Object? _error;

  bool _showDrivers = true;
  bool _showTrips = true;
  int _tab = 0;
  String? _selDriver;
  String? _selRide;

  bool _mapReady = false;
  bool _fitted = false;
  final _paths = <String, List<LatLng>>{};

  @override
  void initState() {
    super.initState();
    final live = context.read<LiveRepository>();
    final rides = context.read<RideRepository>();
    final drivers = context.read<DriverRepository>();

    _subs.add(
      live.watchOnlineDrivers().listen((d) {
        if (!mounted) return;
        setState(() {
          _drivers = d;
          _driversLoaded = true;
        });
        _maybeFit();
      }, onError: _onError),
    );
    _subs.add(
      rides.watchActiveRides().listen((r) {
        if (!mounted) return;
        setState(() {
          _rides = r;
          _ridesLoaded = true;
        });
        _maybeFit();
      }, onError: _onError),
    );
    _subs.add(
      drivers.watchApplicants(ApplicantKind.driver).listen((list) {
        if (!mounted) return;
        setState(() => _people = {for (final a in list) a.id: a});
      }, onError: (_) {}),
    );

    // Stale drivers disappear without any new document arriving.
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  void _onError(Object e) {
    if (mounted) setState(() => _error = e);
  }

  @override
  void dispose() {
    _tick?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _map.dispose();
    super.dispose();
  }

  List<LatLng> _pathFor(Ride r) {
    final key = '${r.id}:${r.polyline.length}';
    return _paths.putIfAbsent(
      key,
      () => r.polyline.isEmpty ? const [] : decodePolyline(r.polyline),
    );
  }

  List<LiveDriver> get _liveDrivers {
    final now = DateTime.now();
    return _drivers.where((d) => d.isLive(now)).toList();
  }

  void _maybeFit() {
    if (_fitted || !_mapReady || !_driversLoaded || !_ridesLoaded) return;
    _fitAll();
    _fitted = true;
  }

  void _fitAll() {
    if (!_mapReady) return;
    final pts = <LatLng>[
      for (final d in _liveDrivers) d.position,
      for (final r in _rides)
        if (r.pickup.hasLocation) r.pickup.latLng,
    ];
    if (pts.isEmpty) {
      _map.move(
        const LatLng(AppConfig.mapCenterLat, AppConfig.mapCenterLng),
        11,
      );
      return;
    }
    if (pts.length == 1) {
      _map.move(pts.first, 14);
      return;
    }
    _map.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(pts),
        padding: const EdgeInsets.all(70),
        maxZoom: 15,
      ),
    );
  }

  void _focus(LatLng p) {
    if (!_mapReady) return;
    _map.move(p, math.max(_map.camera.zoom, 14));
  }

  void _selectDriver(LiveDriver d) {
    setState(() {
      _selDriver = d.uid;
      _selRide = null;
    });
    _focus(d.position);
  }

  void _selectRide(Ride r) {
    setState(() {
      _selRide = r.id;
      _selDriver = null;
    });
    if (r.pickup.hasLocation) _focus(r.pickup.latLng);
  }

  void _clearSelection() => setState(() {
    _selDriver = null;
    _selRide = null;
  });

  @override
  Widget build(BuildContext context) {
    final loaded = _driversLoaded && _ridesLoaded;
    return PageScaffold(
      title: 'Live map',
      subtitle: 'Online drivers and running trips, updated in real time.',
      scroll: false,
      actions: [
        OutlinedButton.icon(
          onPressed: _fitAll,
          icon: const Icon(Icons.center_focus_strong_outlined, size: 18),
          label: const Text('Show everything'),
        ),
      ],
      child: _error != null
          ? ErrorState(error: _error!)
          : !loaded
          ? const LoadingState()
          : LayoutBuilder(
              builder: (context, cons) {
                final wide = cons.maxWidth >= 900;
                final map = _buildMap(context);
                final panel = _buildPanel(context);
                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: map),
                      const SizedBox(width: 16),
                      SizedBox(width: 340, child: panel),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: map),
                    const SizedBox(height: 12),
                    Expanded(flex: 2, child: panel),
                  ],
                );
              },
            ),
    );
  }

  // ----- map

  Widget _buildMap(BuildContext context) {
    final c = context.c;
    final drivers = _liveDrivers;
    final busy = drivers.where((d) => d.busy).length;

    final polylines = <Polyline>[];
    final markers = <Marker>[];

    if (_showTrips) {
      for (final r in _rides) {
        final selected = r.id == _selRide;
        final path = _pathFor(r);
        if (path.length >= 2) {
          polylines.add(
            Polyline(
              points: path,
              strokeWidth: selected ? 6 : 3.5,
              color: selected ? c.primary : c.primary.tint(0.45),
            ),
          );
        }
        if (r.pickup.hasLocation && r.status != RideStatus.inProgress) {
          markers.add(
            Marker(
              point: r.pickup.latLng,
              width: 26,
              height: 26,
              child: GestureDetector(
                onTap: () => _selectRide(r),
                child: MapPin(
                  color: r.status == RideStatus.searching ? c.warn : c.good,
                  label: 'A',
                  size: selected ? 30 : 24,
                ),
              ),
            ),
          );
        }
        if (r.dropoff.hasLocation &&
            (selected || r.status == RideStatus.inProgress)) {
          markers.add(
            Marker(
              point: r.dropoff.latLng,
              width: 26,
              height: 26,
              child: GestureDetector(
                onTap: () => _selectRide(r),
                child: MapPin(
                  color: c.bad,
                  label: 'B',
                  size: selected ? 30 : 24,
                ),
              ),
            ),
          );
        }
      }
    }

    if (_showDrivers) {
      for (final d in drivers) {
        final selected = d.uid == _selDriver;
        final moving = d.speed > 1.0 && d.heading >= 0;
        markers.add(
          Marker(
            point: d.position,
            width: 40,
            height: 40,
            child: GestureDetector(
              onTap: () => _selectDriver(d),
              child: Container(
                decoration: selected
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: c.primary, width: 2.5),
                      )
                    : null,
                padding: EdgeInsets.all(selected ? 2 : 4),
                child: Transform.rotate(
                  angle: moving ? d.heading * math.pi / 180 : 0,
                  child: MapPin(
                    color: d.busy ? c.info : c.live,
                    icon: moving
                        ? Icons.navigation_rounded
                        : Icons.directions_car_filled_rounded,
                    size: 32,
                  ),
                ),
              ),
            ),
          ),
        );
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: c.border)),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: const LatLng(
                  AppConfig.mapCenterLat,
                  AppConfig.mapCenterLng,
                ),
                initialZoom: 11,
                minZoom: 3,
                maxZoom: 19,
                onMapReady: () {
                  _mapReady = true;
                  _maybeFit();
                },
                onTap: (_, __) => _clearSelection(),
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                themedTileLayer(context),
                PolylineLayer(polylines: polylines),
                MarkerLayer(markers: markers),
              ],
            ),
            MapZoomControls(controller: _map),
            const MapAttribution(),
            // Layer switches and counters.
            Positioned(
              left: 12,
              top: 12,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _LayerChip(
                    label: 'Drivers ${drivers.length}',
                    sub: '$busy on trip',
                    color: c.live,
                    on: _showDrivers,
                    onTap: () => setState(() => _showDrivers = !_showDrivers),
                  ),
                  _LayerChip(
                    label: 'Trips ${_rides.length}',
                    sub:
                        '${_rides.where((r) => r.status == RideStatus.searching).length} searching',
                    color: c.primary,
                    on: _showTrips,
                    onTap: () => setState(() => _showTrips = !_showTrips),
                  ),
                ],
              ),
            ),
            if (_selDriver != null || _selRide != null)
              Positioned(
                left: 12,
                bottom: 28,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: _selectionCard(context),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _selectionCard(BuildContext context) {
    final c = context.c;
    Widget shell(Widget child) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12)],
      ),
      child: child,
    );

    if (_selDriver != null) {
      final d = _drivers.where((x) => x.uid == _selDriver).firstOrNull;
      if (d == null)
        return shell(Text('This driver went offline.', style: context.tsBody));
      final p = _people[d.uid];
      return shell(
        Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Avatar(name: p?.name ?? '?', url: p?.photoUrl ?? '', size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p?.name ?? 'Driver ${Fmt.shortId(d.uid)}',
                        style: context.tsBodyStrong,
                      ),
                      Text(
                        [
                          p?.vehicle.title ?? '',
                          p?.vehicle.plate ?? '',
                        ].where((s) => s.isNotEmpty).join(' · '),
                        style: context.tsSmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _clearSelection,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                d.busy
                    ? const StatusChip('On a trip', Tone.info, dot: true)
                    : const StatusChip('Free', Tone.good, dot: true),
                for (final cat in d.categories)
                  StatusChip(categoryLabel(cat), Tone.neutral),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Speed ${d.speedKmh.round()} km/h · updated ${Fmt.ago(d.updatedAt)}',
              style: context.tsSmall,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () =>
                    context.go(Routes.applicant(ApplicantKind.driver, d.uid)),
                child: const Text('Open driver'),
              ),
            ),
          ],
        ),
      );
    }

    final r = _rides.where((x) => x.id == _selRide).firstOrNull;
    if (r == null)
      return shell(Text('This ride has ended.', style: context.tsBody));
    return shell(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Ride #${Fmt.shortId(r.id)}', style: context.tsBodyStrong),
              const SizedBox(width: 8),
              StatusChip.ride(r.status),
              const Spacer(),
              IconButton(
                onPressed: _clearSelection,
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${r.pickup.address}\n→ ${r.dropoff.address}',
            style: context.tsBody,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            '${r.passengerName} · ${r.hasDriver ? r.driverName : 'no driver yet'} · ${Fmt.money(r.fare)}',
            style: context.tsSmall,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: () => context.go(Routes.ride(r.id)),
              child: const Text('Open ride'),
            ),
          ),
        ],
      ),
    );
  }

  // ----- side panel

  Widget _buildPanel(BuildContext context) {
    final c = context.c;
    final drivers = _liveDrivers
      ..sort((a, b) {
        if (a.busy != b.busy) return a.busy ? 1 : -1;
        final an = _people[a.uid]?.name ?? '';
        final bn = _people[b.uid]?.name ?? '';
        return an.compareTo(bn);
      });
    final rides = [..._rides]
      ..sort(
        (a, b) => (b.createdAt ?? DateTime(2000)).compareTo(
          a.createdAt ?? DateTime(2000),
        ),
      );

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: UnderlineTabs<int>(
              value: _tab,
              options: {
                0: 'Drivers ${drivers.length}',
                1: 'Trips ${rides.length}',
              },
              onChanged: (v) => setState(() => _tab = v),
            ),
          ),
          Expanded(
            child: _tab == 0
                ? (drivers.isEmpty
                      ? const EmptyState(
                          icon: Icons.directions_car_outlined,
                          title: 'No drivers online',
                          message: 'Drivers appear here when they go online in the driver app.',
                        )
                      : ListView.builder(
                          itemCount: drivers.length,
                          itemBuilder: (context, i) =>
                              _driverTile(context, drivers[i]),
                        ))
                : (rides.isEmpty
                      ? const EmptyState(
                          icon: Icons.route_outlined,
                          title: 'No trips right now',
                          message:
                              'Running rides appear here with their route.',
                        )
                      : ListView.builder(
                          itemCount: rides.length,
                          itemBuilder: (context, i) =>
                              _rideTile(context, rides[i]),
                        )),
          ),
        ],
      ),
    );
  }

  Widget _driverTile(BuildContext context, LiveDriver d) {
    final c = context.c;
    final p = _people[d.uid];
    final sel = d.uid == _selDriver;
    return InkWell(
      onTap: () {
        setState(() => _showDrivers = true);
        _selectDriver(d);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: sel ? c.primarySoft : null,
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            Avatar(name: p?.name ?? '?', url: p?.photoUrl ?? '', size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p?.name ?? 'Driver ${Fmt.shortId(d.uid)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tsBodyStrong,
                  ),
                  Text(
                    '${p?.vehicle.plate ?? ''} · ${Fmt.ago(d.updatedAt)}'
                        .replaceFirst(RegExp(r'^ · '), ''),
                    style: context.tsSmall,
                  ),
                ],
              ),
            ),
            d.busy
                ? const StatusChip('On trip', Tone.info)
                : const StatusChip('Free', Tone.good),
          ],
        ),
      ),
    );
  }

  Widget _rideTile(BuildContext context, Ride r) {
    final c = context.c;
    final sel = r.id == _selRide;
    return InkWell(
      onTap: () {
        setState(() => _showTrips = true);
        _selectRide(r);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        decoration: BoxDecoration(
          color: sel ? c.primarySoft : null,
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusChip.ride(r.status),
                const Spacer(),
                Text(
                  Fmt.money(r.fare),
                  style: context.tsNum.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              r.pickup.address,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tsBody,
            ),
            Text(
              '→ ${r.dropoff.address}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tsSmall,
            ),
            const SizedBox(height: 2),
            Text(
              '${r.passengerName} · ${r.hasDriver ? r.driverName : 'searching for a driver'}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.tsSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _LayerChip extends StatelessWidget {
  const _LayerChip({
    required this.label,
    required this.sub,
    required this.color,
    required this.on,
    required this.onTap,
  });

  final String label;
  final String sub;
  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: c.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: on ? color : c.border,
              width: on ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: on ? color : c.muted,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: context.tsBodyStrong.copyWith(
                      color: on ? c.ink : c.muted,
                    ),
                  ),
                  Text(sub, style: context.tsSmall.copyWith(fontSize: 11.5)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
