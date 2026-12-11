import 'package:material_ui/material_ui.dart';

import '../../features/citizen/models/report_models.dart';
import '../../features/citizen/widgets/report_preview_sheet.dart';

/// Shared chronological timeline for report creation, votes, and authority status updates (E7 & E10).
class ReportHistoryTimeline extends StatelessWidget {
  final List<ReportHistoryItem> history;

  const ReportHistoryTimeline({
    super.key,
    required this.history,
  });

  IconData _iconFor(ReportHistoryItem item) => switch (item.type) {
        'Create' => Icons.add_location_alt_rounded,
        'StatusChange' => Icons.sync_alt_rounded,
        'Confirm' => Icons.thumb_up_alt_rounded,
        'Deny' => Icons.thumb_down_alt_rounded,
        _ => Icons.history_rounded,
      };

  Color _colorFor(BuildContext context, ReportHistoryItem item) {
    if (item.status != null) {
      return statusColor(item.status!);
    }
    return switch (item.type) {
      'Confirm' => Colors.green.shade700,
      'Deny' => Colors.red.shade700,
      _ => Theme.of(context).colorScheme.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (history.isEmpty) {
      return Text(
        'Nu există intrări în istoric pentru această sesizare.',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < history.length; i++) ...[
          _HistoryRow(
            item: history[i],
            icon: _iconFor(history[i]),
            color: _colorFor(context, history[i]),
            isLast: i == history.length - 1,
          ),
        ],
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final ReportHistoryItem item;
  final IconData icon;
  final Color color;
  final bool isLast;

  const _HistoryRow({
    required this.item,
    required this.icon,
    required this.color,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 32,
            child: Column(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: color.withValues(alpha: 0.15),
                  child: Icon(icon, size: 15, color: color),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        item.actionLabelRo,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (item.statusLabelRo != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item.statusLabelRo!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      formatReportDate(item.createdAt),
                      if (item.institutionName != null &&
                          item.institutionName!.trim().isNotEmpty)
                        item.institutionName!,
                    ].join(' • '),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (item.note != null && item.note!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Text(
                        item.note!,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
