import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';

const kOsloCenter = LatLng(59.9139, 10.7522);
const kTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const kTileUserAgent = 'com.znext.wyl_admin';

/// Round map pin with an icon.
class MapPin extends StatelessWidget {
  const MapPin({super.key, required this.color, required this.icon, this.size = 34});
  final Color color;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.55),
    );
  }
}

/// Car marker that points in the driving direction.
class CarMarker extends StatelessWidget {
  const CarMarker({super.key, required this.color, required this.heading, this.selected = false});
  final Color color;
  final double heading;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        if (selected)
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: color.withOpacity(0.22), shape: BoxShape.circle),
          ),
        Transform.rotate(
          angle: heading < 0 ? 0 : heading * math.pi / 180,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2.5),
              boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Icon(heading < 0 ? Icons.local_taxi_rounded : Icons.navigation_rounded,
                color: Colors.white, size: 16),
          ),
        ),
      ],
    );
  }
}

/// Map of one trip: route, pickup, drop-off and (optional) the driver.
class RouteMap extends StatelessWidget {
  const RouteMap({super.key, required this.route, this.pickup, this.dropoff, this.driver, this.driverHeading = -1, this.height = 320});
  final List<LatLng> route;
  final LatLng? pickup;
  final LatLng? dropoff;
  final LatLng? driver;
  final double driverHeading;
  final double height;

  @override
  Widget build(BuildContext context) {
    final points = <LatLng>[
      ...route,
      if (pickup != null) pickup!,
      if (dropoff != null) dropoff!,
      if (driver != null) driver!,
    ];
    final spread = points.length < 2
        ? 0.0
        : points.map((p) => p.latitude).reduce(math.max) -
            points.map((p) => p.latitude).reduce(math.min) +
            points.map((p) => p.longitude).reduce(math.max) -
            points.map((p) => p.longitude).reduce(math.min);

    final options = spread > 0.0005
        ? MapOptions(
            initialCameraFit: CameraFit.bounds(
              bounds: LatLngBounds.fromPoints(points),
              padding: const EdgeInsets.all(48),
            ),
          )
        : MapOptions(
            initialCenter: points.isEmpty ? kOsloCenter : points.first,
            initialZoom: points.isEmpty ? 11 : 15,
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: height,
        child: FlutterMap(
          options: options,
          children: [
            TileLayer(urlTemplate: kTileUrl, userAgentPackageName: kTileUserAgent),
            if (route.length > 1)
              PolylineLayer(polylines: [
                Polyline(points: route, strokeWidth: 5, color: Brand.primary),
              ]),
            MarkerLayer(markers: [
              if (pickup != null)
                Marker(
                  point: pickup!,
                  width: 34,
                  height: 34,
                  child: const MapPin(color: Brand.success, icon: Icons.trip_origin_rounded),
                ),
              if (dropoff != null)
                Marker(
                  point: dropoff!,
                  width: 34,
                  height: 34,
                  child: const MapPin(color: Brand.danger, icon: Icons.flag_rounded),
                ),
              if (driver != null)
                Marker(
                  point: driver!,
                  width: 46,
                  height: 46,
                  child: CarMarker(color: Brand.navy, heading: driverHeading, selected: true),
                ),
            ]),
          ],
        ),
      ),
    );
  }
}
