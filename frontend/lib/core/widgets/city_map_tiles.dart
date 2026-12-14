import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:material_ui/material_ui.dart';

import '../../features/citizen/models/report_models.dart';
import '../theme/report_colors.dart';

/// Least-squares fitted Google-Maps-Dark matrix for OpenStreetMap tiles:
/// calm navy-slate urban blocks, toned-down steel-blue boulevards, dark teal-emerald parks, deep navy water.
const ColorFilter _darkMapColorFilter = ColorFilter.matrix(<double>[
  0.1854, -0.7657, -0.2737, 0, 226.7,
  -0.0073, -0.3526, -0.5190, 0, 240.8,
  0.2594, -0.7780, -0.3617, 0, 258.2,
  0, 0, 0, 1, 0,
]);

/// Matches the map canvas color so rapid zoom/pan never flashes bright white edges in Dark mode.
Color mapBackgroundColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF1D2735)
        : const Color(0xFFEAECE8);

/// Returns OpenStreetMap tiles (full Bucharest street/building detail, no API key).
/// Applies ONE single ColorFiltered pass over the entire TileLayer in Dark mode
/// (avoids 20+ per-tile saveLayer() GPU passes during pan/zoom).
List<Widget> buildAdaptiveTileLayers(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final tileLayer = TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'ro.cityhero.app',
    maxNativeZoom: 19,
    panBuffer: 0,
    tileDisplay: const TileDisplay.instantaneous(),
  );

  if (isDark) {
    return [
      ColorFiltered(
        colorFilter: _darkMapColorFilter,
        child: tileLayer,
      ),
    ];
  }

  return [tileLayer];
}

const List<Color> _sectorPalette = [
  Color(0xFF2563EB),
  Color(0xFF0D9488),
  Color(0xFF16A34A),
  Color(0xFFD97706),
  Color(0xFF9333EA),
  Color(0xFFDC2626),
];

/// Renders official administrative boundaries (Bucharest city perimeter + Sectors 1-6).
Widget buildSectorPolygonLayer(
  BuildContext context,
  List<CoverageZoneItem> zones,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final cityZones =
      zones.where((z) => z.isCityWide && z.polygon.length >= 3).toList();
  final sectorZones =
      zones.where((z) => !z.isCityWide && z.polygon.length >= 3).toList();
  if (sectorZones.isEmpty && cityZones.isEmpty) {
    return const SizedBox.shrink();
  }

  return PolygonLayer(
    simplificationTolerance: 0,
    drawLabelsLast: true,
    polygons: [
      for (var i = 0; i < sectorZones.length; i++)
        Polygon(
          points: sectorZones[i]
              .polygon
              .map((pt) => LatLng(pt[0], pt[1]))
              .toList(),
          color: _sectorPalette[i % _sectorPalette.length]
              .withValues(alpha: isDark ? 0.14 : 0.10),
          borderColor: _sectorPalette[i % _sectorPalette.length]
              .withValues(alpha: isDark ? 0.80 : 0.72),
          borderStrokeWidth: 2.0,
          label: sectorZones[i].name,
          labelPlacementCalculator:
              const PolygonLabelPlacementCalculator.polylabel(precision: 0.001),
          labelStyle: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            shadows: [
              Shadow(
                blurRadius: 4,
                color: isDark ? Colors.black87 : Colors.white,
              ),
              Shadow(
                blurRadius: 2,
                color: isDark ? Colors.black54 : Colors.white,
              ),
            ],
          ),
        ),
      for (final city in cityZones)
        Polygon(
          points: city.polygon.map((pt) => LatLng(pt[0], pt[1])).toList(),
          color: null,
          borderColor: (isDark ? Colors.white : const Color(0xFF0F172A))
              .withValues(alpha: isDark ? 0.65 : 0.58),
          borderStrokeWidth: 2.5,
        ),
    ],
  );
}

/// Live preview marker for the E5 report form, reacting dynamically to selected category & severity.
class DraftPinMarker extends StatelessWidget {
  final int categoryId;
  final String categoryName;
  final int severity;
  final double size;

  const DraftPinMarker({
    super.key,
    required this.categoryId,
    required this.categoryName,
    required this.severity,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    final color = severityColorFor(severity, Brightness.light);
    final icon = categoryIconFor(categoryId, categoryName);
    return _CirclePinBadge(color: color, icon: icon, size: size);
  }
}

/// Crisp circular category-icon map marker with white ring and lightweight shadow.
class ReportPinMarker extends StatelessWidget {
  final ReportItem report;
  final double size;

  const ReportPinMarker({
    super.key,
    required this.report,
    this.size = 34,
  });

  @override
  Widget build(BuildContext context) {
    final color = markerColorFor(report, Brightness.light);
    final IconData icon;
    if (report.status == 'Resolved') {
      icon = Icons.check_rounded;
    } else if (report.status == 'Rejected' || report.status == 'Duplicate') {
      icon = Icons.block_rounded;
    } else {
      icon = categoryIconFor(report.categoryId, report.categoryName);
    }

    return _CirclePinBadge(color: color, icon: icon, size: size);
  }
}

class _CirclePinBadge extends StatelessWidget {
  final Color color;
  final IconData icon;
  final double size;

  const _CirclePinBadge({
    required this.color,
    required this.icon,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: size * 0.52, color: Colors.white),
        ),
        CustomPaint(
          size: const Size(10, 6),
          painter: _PinTipPainter(color: color),
        ),
      ],
    );
  }
}

class _PinTipPainter extends CustomPainter {
  final Color color;
  const _PinTipPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PinTipPainter oldDelegate) =>
      oldDelegate.color != color;
}
