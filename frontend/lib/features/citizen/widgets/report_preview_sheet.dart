import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/report_colors.dart';
import '../../../core/widgets/photo_zoom_dialog.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';

Color statusColor(String status, [Brightness brightness = Brightness.light]) =>
    statusColorFor(status, brightness);

Color pinColor(ReportItem report) => markerColorFor(report);

String formatReportDate(DateTime dt) {
  final local = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year} ${two(local.hour)}:${two(local.minute)}';
}

Future<void> showReportPreviewSheet(
  BuildContext context,
  ReportItem report, {
  VoidCallback? onOpenDetails,
  VoidCallback? onReportChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _ReportPreviewSheetContent(
      initialReport: report,
      onOpenDetails: onOpenDetails,
      onReportChanged: onReportChanged,
    ),
  );
}

class _ReportPreviewSheetContent extends StatefulWidget {
  final ReportItem initialReport;
  final VoidCallback? onOpenDetails;
  final VoidCallback? onReportChanged;

  const _ReportPreviewSheetContent({
    required this.initialReport,
    this.onOpenDetails,
    this.onReportChanged,
  });

  @override
  State<_ReportPreviewSheetContent> createState() =>
      _ReportPreviewSheetContentState();
}

class _ReportPreviewSheetContentState
    extends State<_ReportPreviewSheetContent> {
  late ReportItem _report;
  ReportDetails? _details;
  bool _loadingDetails = true;
  bool _voting = false;
  String? _feedbackMessage;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _report = widget.initialReport;
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchDetails());
  }

  Future<void> _fetchDetails() async {
    try {
      final details = await context
          .read<ReportsService>()
          .getReportDetails(_report.id);
      if (!mounted) return;
      setState(() {
        _details = details;
        _report = details;
      });
    } catch (_) {
      // Degrade gracefully when details endpoint is unavailable.
    } finally {
      if (mounted) setState(() => _loadingDetails = false);
    }
  }

  Future<void> _quickVote(String type) async {
    setState(() {
      _voting = true;
      _feedbackMessage = null;
      _isError = false;
    });

    try {
      final result = await context
          .read<ReportsService>()
          .voteReport(_report.id, type);
      if (!mounted) return;
      setState(() {
        _report = result.report;
        if (_details != null) {
          _details = ReportDetails(
            id: result.report.id,
            categoryId: result.report.categoryId,
            categoryName: result.report.categoryName,
            description: result.report.description,
            severity: result.report.severity,
            latitude: result.report.latitude,
            longitude: result.report.longitude,
            photoPath: result.report.photoPath,
            createdAt: result.report.createdAt,
            status: result.report.status,
            statusDate: result.report.statusDate,
            confirmations: result.report.confirmations,
            denials: result.report.denials,
            heatScore: result.report.heatScore,
            history: _details!.history,
            latestAuthorityNote: _details!.latestAuthorityNote,
            currentUserVote: type,
            isOwnReport: _details!.isOwnReport,
          );
        }
        _feedbackMessage = result.message;
        _isError = false;
      });
      widget.onReportChanged?.call();

      if (result.leveledUp) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            key: const Key('level_up_dialog'),
            icon: const Icon(
              Icons.emoji_events_rounded,
              size: 44,
              color: Colors.amber,
            ),
            title: Text('Ai atins nivelul ${result.currentLevel}!'),
            content: Text(
              'Ai acum ${result.currentXp} XP pentru contribuțiile tale în CityHero.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Continuă'),
              ),
            ],
          ),
        );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _feedbackMessage = e.message;
        _isError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _feedbackMessage = 'Votul nu a putut fi înregistrat.';
        _isError = true;
      });
    } finally {
      if (mounted) setState(() => _voting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reportsService = context.read<ReportsService>();
    final photoUrl = _report.photoPath != null
        ? reportsService.resolvePhotoUrl(_report.photoPath!)
        : null;
    final sevColor = severityColorFor(_report.severity, theme.brightness);

    final details = _details;
    final canVote = !_loadingDetails &&
        details != null &&
        details.isOpen &&
        !details.isOwnReport &&
        details.currentUserVote == null;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: sevColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    categoryIconFor(_report.categoryId, _report.categoryName),
                    size: 20,
                    color: sevColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _report.categoryName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      StatusPill(status: _report.status),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('preview_close_button'),
                  tooltip: 'Închide',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                HeatScoreBadge(heatScore: _report.heatScore),
                _MetaBadge(
                  icon: Icons.warning_amber_rounded,
                  label: 'Gravitate ${_report.severity}/5',
                  color: sevColor,
                ),
                _MetaBadge(
                  icon: Icons.thumb_up_outlined,
                  label: '${_report.confirmations} confirmări',
                ),
                _MetaBadge(
                  icon: Icons.thumb_down_outlined,
                  label: '${_report.denials} infirmări',
                ),
                _MetaBadge(
                  icon: Icons.schedule_outlined,
                  label: formatReportDate(_report.createdAt),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _report.description,
              style: theme.textTheme.bodyLarge,
            ),
            if (photoUrl != null) ...[
              const SizedBox(height: 14),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => showPhotoZoomDialog(context, photoUrl),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    photoUrl,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      height: 100,
                      color: theme.colorScheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: const Text('Fotografia nu a putut fi încărcată.'),
                    ),
                  ),
                ),
              ),
            ],
            if (!_loadingDetails && details != null && details.isOpen) ...[
              if (details.isOwnReport) ...[
                const SizedBox(height: 12),
                Text(
                  'Aceasta este propria ta sesizare.',
                  key: const Key('preview_own_report_note'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ] else if (details.currentUserVote != null &&
                  _feedbackMessage == null) ...[
                const SizedBox(height: 12),
                Row(
                  key: const Key('preview_already_voted_note'),
                  children: [
                    Icon(
                      details.currentUserVote == 'Confirm'
                          ? Icons.check_circle_outline_rounded
                          : Icons.cancel_outlined,
                      size: 16,
                      color: details.currentUserVote == 'Confirm'
                          ? statusColorFor('Resolved', theme.brightness)
                          : severityColorFor(5, theme.brightness),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      details.currentUserVote == 'Confirm'
                          ? 'Ai confirmat deja această sesizare.'
                          : 'Ai infirmat deja această sesizare.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ],
            if (_feedbackMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                key: const Key('preview_feedback_banner'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: (_isError
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _feedbackMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _isError
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                if (canVote) ...[
                  FilledButton.icon(
                    key: const Key('preview_quick_confirm_button'),
                    onPressed: _voting ? null : () => _quickVote('Confirm'),
                    icon: _voting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.thumb_up_alt_rounded, size: 18),
                    label: const Text('Confirmă (+2 XP)'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('preview_quick_deny_button'),
                    onPressed: _voting ? null : () => _quickVote('Deny'),
                    icon: const Icon(Icons.thumb_down_alt_outlined, size: 18),
                    label: const Text('Infirmă'),
                  ),
                ],
                if (widget.onOpenDetails != null)
                  OutlinedButton.icon(
                    key: const Key('open_report_details_button'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onOpenDetails!();
                    },
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Vezi detalii & istoric'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _MetaBadge({
    required this.icon,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = color ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
