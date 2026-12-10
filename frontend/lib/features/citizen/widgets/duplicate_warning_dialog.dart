import 'package:material_ui/material_ui.dart';

import '../models/report_models.dart';
import 'report_preview_sheet.dart';

enum DuplicateDecision { confirmExisting, createNew, cancel }

/// Screen E6 — Avertizare duplicat (10–50m from an existing open report in the same category).
Future<DuplicateDecision> showDuplicateWarningDialog(
  BuildContext context, {
  required NearbyDuplicateWarning warning,
  String? photoUrl,
}) async {
  final result = await showDialog<DuplicateDecision>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) {
      final theme = Theme.of(ctx);
      final r = warning.report;
      final screenWidth = MediaQuery.sizeOf(ctx).width;
      final dialogWidth = (screenWidth - 80).clamp(260.0, 420.0);

      return AlertDialog(
        key: const Key('duplicate_warning_dialog'),
        icon: Icon(
          Icons.warning_amber_rounded,
          size: 40,
          color: theme.colorScheme.error,
        ),
        title: const Text('Sesizare similară în apropiere'),
        content: SizedBox(
          width: dialogWidth,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(warning.message),
                const SizedBox(height: 12),
                Card(
                  color: theme.colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.categoryName,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Text(
                              '~${warning.distanceMeters.toStringAsFixed(0)} m',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(r.description),
                        const SizedBox(height: 8),
                        Text(
                          'Stare: ${r.statusLabelRo} • ${r.confirmations} confirmări • ${formatReportDate(r.createdAt)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (photoUrl != null) ...[
                          const SizedBox(height: 10),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              height: 140,
                              width: dialogWidth - 32,
                              child: Image.network(
                                photoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            key: const Key('e6_cancel_button'),
            onPressed: () => Navigator.of(ctx).pop(DuplicateDecision.cancel),
            child: const Text('Anulează'),
          ),
          OutlinedButton(
            key: const Key('e6_create_new_button'),
            onPressed: () => Navigator.of(ctx).pop(DuplicateDecision.createNew),
            child: const Text('Nu, este altă problemă'),
          ),
          FilledButton(
            key: const Key('e6_confirm_existing_button'),
            onPressed: () =>
                Navigator.of(ctx).pop(DuplicateDecision.confirmExisting),
            child: const Text('Confirmă'),
          ),
        ],
      );
    },
  );

  return result ?? DuplicateDecision.cancel;
}
