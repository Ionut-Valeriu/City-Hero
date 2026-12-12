import 'package:material_ui/material_ui.dart';

import '../../features/citizen/models/report_models.dart';

/// Shared City Health % indicator bar (#53) displayed on E3 (Citizen Map) and E9 (Authority Dashboard).
class CityHealthBar extends StatelessWidget {
  final CityHealthInfo? cityHealth;
  final bool isLoading;
  final EdgeInsetsGeometry padding;

  const CityHealthBar({
    super.key,
    required this.cityHealth,
    this.isLoading = false,
    this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 0),
  });

  Color _tierColor(String tier, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (tier) {
      'Green' => isDark ? const Color(0xFF56CC86) : Colors.green.shade700,
      'Renovation' => isDark ? const Color(0xFFF5B942) : Colors.amber.shade800,
      _ => isDark ? const Color(0xFFF07B56) : Colors.deepOrange.shade700,
    };
  }

  IconData _tierIcon(String tier) => switch (tier) {
        'Green' => Icons.eco_rounded,
        'Renovation' => Icons.construction_rounded,
        _ => Icons.warning_amber_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final info = cityHealth;
    if (info == null) {
      if (!isLoading) return const SizedBox.shrink();
      return Padding(
        padding: padding,
        child: const LinearProgressIndicator(minHeight: 4),
      );
    }

    final theme = Theme.of(context);
    final color = _tierColor(info.tier, theme.brightness);
    final progress = (info.cityHealth / 100.0).clamp(0.0, 1.0);

    return Padding(
      padding: padding,
      child: Tooltip(
        message: 'Procentul sesizărilor eligibile rezolvate în ultimele 30 de zile',
        child: Card(
          key: const Key('city_health_bar'),
          margin: EdgeInsets.zero,
          color: color.withValues(
            alpha: theme.brightness == Brightness.dark ? 0.12 : 0.07,
          ),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: color.withValues(alpha: 0.32)),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(_tierIcon(info.tier), size: 18, color: color),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Sănătatea orașului (30 zile)',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        info.tierLabelRo,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${info.cityHealth}%',
                      key: const Key('city_health_percent_text'),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: color,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    key: const Key('city_health_progress_bar'),
                    value: progress,
                    minHeight: 8,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.18),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
