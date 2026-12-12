import 'package:material_ui/material_ui.dart';

import '../../features/citizen/models/report_models.dart';

/// Unified semantic color system & category icons adapted for Light and Dark mode.
Color statusColorFor(String status, [Brightness brightness = Brightness.light]) {
  final dark = brightness == Brightness.dark;
  return switch (status) {
    'Registered' => dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
    'InReview' => dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
    'InProgress' => dark ? const Color(0xFF2DD4BF) : const Color(0xFF0D9488),
    'Resolved' => dark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A),
    'Rejected' || 'Duplicate' =>
      dark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
    _ => dark ? const Color(0xFFFB923C) : const Color(0xFFEA580C),
  };
}

Color severityColorFor(
  int severity, [
  Brightness brightness = Brightness.light,
]) {
  final dark = brightness == Brightness.dark;
  return switch (severity) {
    5 => dark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
    4 => dark ? const Color(0xFFFB923C) : const Color(0xFFEA580C),
    3 => dark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
    _ => dark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB),
  };
}

Color markerColorFor(ReportItem report, [Brightness brightness = Brightness.light]) {
  if (report.status == 'Resolved') {
    return statusColorFor('Resolved', brightness);
  }
  if (report.status == 'Rejected' || report.status == 'Duplicate') {
    return statusColorFor(report.status, brightness);
  }
  return severityColorFor(report.severity, brightness);
}

IconData categoryIconFor(int categoryId, String categoryName) {
  final lower = categoryName.toLowerCase();
  if (categoryId == 1 || lower.contains('străz') || lower.contains('trotuar')) {
    return Icons.edit_road_rounded;
  }
  if (categoryId == 2 || lower.contains('iluminat')) {
    return Icons.lightbulb_outline_rounded;
  }
  if (categoryId == 3 || lower.contains('salubrit')) {
    return Icons.delete_outline_rounded;
  }
  if (categoryId == 4 || lower.contains('deșeu') || lower.contains('deseu')) {
    return Icons.report_problem_outlined;
  }
  if (categoryId == 5 || lower.contains('parc') || lower.contains('spații verzi')) {
    return Icons.park_outlined;
  }
  if (categoryId == 6 || lower.contains('mobilier')) {
    return Icons.chair_outlined;
  }
  if (categoryId == 7 || lower.contains('semnaliz') || lower.contains('semafor')) {
    return Icons.traffic_rounded;
  }
  if (categoryId == 8 || lower.contains('parcăr') || lower.contains('parcar')) {
    return Icons.local_parking_rounded;
  }
  if (categoryId == 9 || lower.contains('biciclet')) {
    return Icons.pedal_bike_rounded;
  }
  if (categoryId == 10 || lower.contains('apă') || lower.contains('canal')) {
    return Icons.water_drop_outlined;
  }
  if (categoryId == 11 || lower.contains('șantier') || lower.contains('lucrăr')) {
    return Icons.construction_rounded;
  }
  if (categoryId == 12 || lower.contains('pericol')) {
    return Icons.warning_amber_rounded;
  }
  return Icons.flag_outlined;
}

/// Crisp, compact status badge with a leading semantic dot.
class StatusPill extends StatelessWidget {
  final String status;

  const StatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final color = statusColorFor(status, brightness);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: brightness == Brightness.dark ? 0.16 : 0.11),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            reportStatusLabelRo(status),
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean Heat Score badge pill.
class HeatScoreBadge extends StatelessWidget {
  final int heatScore;
  final bool compact;

  const HeatScoreBadge({
    super.key,
    required this.heatScore,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = heatScore >= 50
        ? (isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626))
        : heatScore >= 35
            ? (isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C))
            : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569));

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: compact ? 13 : 15,
            color: color,
          ),
          const SizedBox(width: 3),
          Text(
            compact ? '$heatScore' : 'Heat $heatScore',
            style: TextStyle(
              color: color,
              fontSize: compact ? 11.5 : 12,
              fontWeight: FontWeight.w700,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}
