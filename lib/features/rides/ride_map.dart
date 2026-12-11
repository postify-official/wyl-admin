import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/polyline.dart';
import '../../data/models/live_driver.dart';
import '../../data/models/ride.dart';
import '../../data/repositories/live_repository.dart';
import '../../shared/widgets/map_parts.dart';

/// Route of one ride: pickup, drop-off, planned path and (while the ride is
/// running) the driver's live position.
class RideMap extends StatefulWidget {
  const RideMap({super.key, required this.ride, this.height = 320});

  final Ride ride;
  final double height;

  @override
  State<RideMap> createState() => _RideMapState();
}

class _RideMapState extends State<RideMap> {
  final _controller = MapController();
  Stream<LiveDriver?>? _driver;
  String? _driverId;

  void _syncDriverStream() {
    final id = widget.ride.status.isActive ? widget.ride.driverId : null;
    if (id == _driverId) return;
    _driverId = id;
    _driver = (id == null || id.isEmpty)
        ? null
        : context.read<LiveRepository>().watchDriver(id);
  }

  @override
  void initState() {
    super.initState();
    _syncDriverStream();
  }

  @override
  void didUpdateWidget(covariant RideMap old) {
    super.didUpdateWidget(old);
    _syncDriverStream();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final r = widget.ride;
    if (!r.pickup.hasLocation && !r.dropoff.hasLocation) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'No coordinates stored for this ride.',
            style: context.tsSmall,
          ),
        ),
      );
    }
    final path = r.polyline.isEmpty ? <LatLng>[] : decodePolyline(r.polyline);
    final points = path.isNotEmpty
        ? path
        : [
            if (r.pickup.hasLocation) r.pickup.latLng,
            if (r.dropoff.hasLocation) r.dropoff.latLng,
          ];
    final center = points.first;

    final options = points.length >= 2
        ? MapOptions(
            initialCameraFit: CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(points),
              padding: const EdgeInsets.all(48),
              maxZoom: 16,
            ),
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
          )
        : MapOptions(
            initialCenter: center,
            initialZoom: 14,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
          );

    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: StreamBuilder<LiveDriver?>(
          stream: _driver,
          builder: (context, snap) {
            final driver = snap.data;
            return Stack(
              children: [
                FlutterMap(
                  mapController: _controller,
                  options: options,
                  children: [
                    themedTileLayer(context),
                    if (path.length >= 2)
                      PolylineLayer(
                        polylines: [
                          Polyline(
                            points: path,
                            strokeWidth: 5,
                            color: c.primary,
                          ),
                        ],
                      ),
                    MarkerLayer(
                      markers: [
                        if (r.pickup.hasLocation)
                          Marker(
                            point: r.pickup.latLng,
                            width: 30,
                            height: 30,
                            child: MapPin(color: c.good, label: 'A'),
                          ),
                        if (r.dropoff.hasLocation)
                          Marker(
                            point: r.dropoff.latLng,
                            width: 30,
                            height: 30,
                            child: MapPin(color: c.bad, label: 'B'),
                          ),
                        if (driver != null)
                          Marker(
                            point: driver.position,
                            width: 34,
                            height: 34,
                            child: Transform.rotate(
                              angle: driver.heading * math.pi / 180,
                              child: MapPin(
                                color: c.live,
                                icon: Icons.navigation_rounded,
                                size: 34,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                MapZoomControls(controller: _controller),
                const MapAttribution(),
              ],
            );
          },
        ),
      ),
    );
  }
}
