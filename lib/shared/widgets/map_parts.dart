import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';

/// Tile layer that follows the light / dark theme (no API key needed).
TileLayer themedTileLayer(BuildContext context) => TileLayer(
  urlTemplate: context.isDark ? AppConfig.darkTiles : AppConfig.lightTiles,
  subdomains: const ['a', 'b', 'c', 'd'],
  userAgentPackageName: AppConfig.tileUserAgent,
);

/// Required credit for the free map tiles.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key});

  @override
  Widget build(BuildContext context) => Positioned(
    right: 0,
    bottom: 0,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      color: context.c.surface.tint(0.8),
      child: Text(
        context.isDark
            ? '© OpenStreetMap contributors © CARTO'
            : '© OpenStreetMap contributors',
        style: TextStyle(fontSize: 10, color: context.c.muted),
      ),
    ),
  );
}

/// Round pin with a letter or icon.
class MapPin extends StatelessWidget {
  const MapPin({
    super.key,
    required this.color,
    this.icon,
    this.label,
    this.size = 30,
  });

  final Color color;
  final IconData? icon;
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 2.5),
      boxShadow: const [BoxShadow(color: Color(0x44000000), blurRadius: 5)],
    ),
    child: icon != null
        ? Icon(icon, size: size * 0.55, color: Colors.white)
        : Text(
            label ?? '',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: size * 0.42,
            ),
          ),
  );
}

/// Zoom buttons for maps.
class MapZoomControls extends StatelessWidget {
  const MapZoomControls({super.key, required this.controller});

  final MapController controller;

  void _zoom(double delta) {
    final cam = controller.camera;
    controller.move(cam.center, (cam.zoom + delta).clamp(3.0, 19.0).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget btn(IconData icon, String tip, VoidCallback onTap) => Tooltip(
      message: tip,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 20)),
      ),
    );
    return Positioned(
      right: 12,
      top: 12,
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            btn(Icons.add_rounded, 'Zoom in', () => _zoom(1)),
            Divider(height: 1, color: c.border),
            btn(Icons.remove_rounded, 'Zoom out', () => _zoom(-1)),
          ],
        ),
      ),
    );
  }
}
