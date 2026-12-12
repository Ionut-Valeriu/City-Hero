import 'package:material_ui/material_ui.dart';

import '../../features/citizen/models/report_models.dart';
import '../theme/report_colors.dart';

/// Clean 4-step civic remediation progress indicator for E7 and E10.
class ReportLifecycleStepper extends StatelessWidget {
  final String status;

  const ReportLifecycleStepper({super.key, required this.status});

  static const _mainSteps = [
    ('Registered', 'Înregistrată'),
    ('InReview', 'În verificare'),
    ('InProgress', 'În lucru'),
    ('Resolved', 'Rezolvată'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isClosedNonResolved = status == 'Rejected' || status == 'Duplicate';

    if (isClosedNonResolved) {
      final closedColor = statusColorFor(status, brightness);
      final steps = [
        ('Înregistrată', true, statusColorFor('Registered', brightness)),
        ('În verificare', true, statusColorFor('InReview', brightness)),
        (reportStatusLabelRo(status), true, closedColor),
      ];
      return _buildStepsRow(context, steps, activeIndex: 2);
    }

    final currentIdx = _mainSteps.indexWhere((s) => s.$1 == status);
    final activeIndex = currentIdx < 0 ? 0 : currentIdx;
    final activeColor = statusColorFor(status, brightness);
    final doneColor = statusColorFor('Resolved', brightness);

    final steps = [
      for (var i = 0; i < _mainSteps.length; i++)
        (
          _mainSteps[i].$2,
          i <= activeIndex,
          i < activeIndex ? doneColor : activeColor,
        ),
    ];

    return _buildStepsRow(context, steps, activeIndex: activeIndex);
  }

  Widget _buildStepsRow(
    BuildContext context,
    List<(String, bool, Color)> steps, {
    required int activeIndex,
  }) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.outlineVariant;

    return Row(
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (i > 0)
                      Expanded(
                        child: Container(
                          height: 2.5,
                          color: i <= activeIndex ? steps[i].$3 : muted,
                        ),
                      ),
                    _StepDot(
                      completed: i < activeIndex,
                      active: i == activeIndex,
                      color: steps[i].$2 ? steps[i].$3 : muted,
                    ),
                    if (i < steps.length - 1)
                      Expanded(
                        child: Container(
                          height: 2.5,
                          color: i < activeIndex ? steps[i + 1].$3 : muted,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  steps[i].$1,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight:
                        i == activeIndex ? FontWeight.w700 : FontWeight.w500,
                    color: i <= activeIndex
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  final bool completed;
  final bool active;
  final Color color;

  const _StepDot({
    required this.completed,
    required this.active,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    if (completed) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
      );
    }
    if (active) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 2.5),
        ),
        child: Center(
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      );
    }
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
      ),
    );
  }
}
