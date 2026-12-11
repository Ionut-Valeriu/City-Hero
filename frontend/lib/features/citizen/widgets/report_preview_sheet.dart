import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/report_models.dart';
import '../services/reports_service.dart';

Color statusColor(String status) => switch (status) {
      'Resolved' => Colors.green,
      'InProgress' => Colors.blue,
      'InReview' => Colors.amber.shade800,
      'Rejected' || 'Duplicate' => Colors.grey,
      _ => Colors.deepOrange,
    };

Color pinColor(ReportItem report) {
  if (report.status == 'Resolved') return Colors.green.shade700;
  if (report.status == 'Rejected' || report.status == 'Duplicate') {
    return Colors.grey.shade600;
  }
  if (report.severity >= 4) return Colors.red.shade700;
  if (report.severity == 3) return Colors.orange.shade800;
  return Colors.blue.shade700;
}

String formatReportDate(DateTime dt) {
  final local = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year} ${two(local.hour)}:${two(local.minute)}';
}

Future<void> showReportPreviewSheet(
  BuildContext context,
  ReportItem report, {
  VoidCallback? onOpenDetails,
}) {
  final reportsService = context.read<ReportsService>();
  final photoUrl = report.photoPath != null
      ? reportsService.resolvePhotoUrl(report.photoPath!)
      : null;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      report.categoryName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Chip(
                    label: Text(report.statusLabelRo),
                    backgroundColor: statusColor(report.status).withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      color: statusColor(report.status),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: const Key('preview_close_button'),
                    tooltip: 'Închide',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(
                    avatar: const Icon(
                      Icons.local_fire_department_rounded,
                      size: 18,
                      color: Colors.deepOrange,
                    ),
                    label: Text('Heat ${report.heatScore}'),
                  ),
                  Chip(
                    avatar: const Icon(Icons.warning_amber_rounded, size: 18),
                    label: Text('Gravitate: ${severityLabelRo(report.severity)}'),
                  ),
                  Chip(
                    avatar: const Icon(Icons.thumb_up_outlined, size: 18),
                    label: Text('${report.confirmations} confirmări'),
                  ),
                  Chip(
                    avatar: const Icon(Icons.schedule_outlined, size: 18),
                    label: Text(formatReportDate(report.createdAt)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                report.description,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 12),
              Text(
                'Coordonate: ${report.latitude.toStringAsFixed(5)}, ${report.longitude.toStringAsFixed(5)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (photoUrl != null) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    photoUrl,
                    height: 220,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      height: 120,
                      color: theme.colorScheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: const Text('Fotografia nu a putut fi încărcată.'),
                    ),
                  ),
                ),
              ],
              if (onOpenDetails != null) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('open_report_details_button'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    onOpenDetails();
                  },
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Vezi detalii, istoric și votează'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
