import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/report_colors.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/city_map_tiles.dart';
import '../../../core/widgets/photo_zoom_dialog.dart';
import '../../../core/widgets/report_history_timeline.dart';
import '../../../core/widgets/report_lifecycle_stepper.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E7 — Detalii sesizare pentru cetățeni (responsive 2-column desktop, stepper, vot Confirmă/Infirmă & istoric).
class ReportDetailsScreen extends StatefulWidget {
  final int reportId;
  final bool disableNetworkTiles;

  const ReportDetailsScreen({
    super.key,
    required this.reportId,
    this.disableNetworkTiles = false,
  });

  @override
  State<ReportDetailsScreen> createState() => _ReportDetailsScreenState();
}

class _ReportDetailsScreenState extends State<ReportDetailsScreen> {
  final _mapController = MapController();
  ReportDetails? _details;
  bool _isLoading = true;
  bool _isVoting = false;
  bool _hasChanged = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDetails());
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadDetails() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final details = await context
          .read<ReportsService>()
          .getReportDetails(widget.reportId);
      if (!mounted) return;
      setState(() => _details = details);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorMessage = 'Nu s-au putut încărca detaliile sesizării.',
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submitVote(String type) async {
    setState(() => _isVoting = true);
    try {
      final result = await context
          .read<ReportsService>()
          .voteReport(widget.reportId, type);
      if (!mounted) return;
      _hasChanged = true;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );

      if (result.leveledUp) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            key: const Key('level_up_dialog'),
            icon: const Icon(
              Icons.emoji_events_rounded,
              size: 48,
              color: Colors.amber,
            ),
            title: Text('Ai atins nivelul ${result.currentLevel}!'),
            content: Text(
              'Felicitări! Ai acum ${result.currentXp} XP pentru contribuția ta în CityHero.',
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

      if (mounted) {
        await _loadDetails();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Votul nu a putut fi înregistrat. Încearcă din nou.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _isVoting = false);
    }
  }

  void _navigateBack() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(_hasChanged);
    } else {
      context.go('/citizen');
    }
  }

  String? _latestInstitutionName(ReportDetails details) {
    for (final item in details.history.reversed) {
      if (item.institutionName != null &&
          item.institutionName!.trim().isNotEmpty) {
        return item.institutionName;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeProvider = context.watch<ThemeProvider>();
    final reportsService = context.read<ReportsService>();
    final details = _details;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _navigateBack();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const Key('e7_back_button'),
            tooltip: 'Înapoi',
            onPressed: _navigateBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(
            'Sesizare #${widget.reportId}',
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: themeProvider.isDark
                  ? 'Comută pe tema luminoasă'
                  : 'Comută pe tema întunecată',
              onPressed: themeProvider.toggle,
              icon: Icon(
                themeProvider.isDark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Reîncarcă',
              onPressed: _isLoading ? null : _loadDetails,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: _isLoading && details == null
            ? const Center(child: CircularProgressIndicator())
            : _errorMessage != null && details == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _errorMessage!,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _loadDetails,
                            child: const Text('Reîncearcă'),
                          ),
                        ],
                      ),
                    ),
                  )
                : details == null
                    ? const SizedBox.shrink()
                    : RefreshIndicator(
                        onRefresh: _loadDetails,
                        child: LayoutBuilder(
                          builder: (ctx, constraints) {
                            final isWide = constraints.maxWidth >= 920;
                            return SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1120,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _buildHeaderCard(context, details),
                                      const SizedBox(height: 14),
                                      if (isWide)
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Expanded(
                                              flex: 3,
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  _buildDescriptionCard(
                                                    context,
                                                    details,
                                                    reportsService,
                                                  ),
                                                  if (details.emailDispatch !=
                                                      null) ...[
                                                    const SizedBox(height: 14),
                                                    _buildEmailDispatchCard(
                                                      context,
                                                      details.emailDispatch!,
                                                    ),
                                                  ],
                                                  if (_hasAuthorityNote(
                                                    details,
                                                  )) ...[
                                                    const SizedBox(height: 14),
                                                    _buildAuthorityNoteCard(
                                                      context,
                                                      details,
                                                    ),
                                                  ],
                                                  const SizedBox(height: 14),
                                                  _buildHistoryCard(
                                                    context,
                                                    details,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              flex: 2,
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  _buildVotingCard(
                                                    context,
                                                    details,
                                                  ),
                                                  const SizedBox(height: 14),
                                                  _buildLocationCard(
                                                    context,
                                                    details,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        )
                                      else ...[
                                        _buildDescriptionCard(
                                          context,
                                          details,
                                          reportsService,
                                        ),
                                        if (details.emailDispatch != null) ...[
                                          const SizedBox(height: 12),
                                          _buildEmailDispatchCard(
                                            context,
                                            details.emailDispatch!,
                                          ),
                                        ],
                                        if (_hasAuthorityNote(details)) ...[
                                          const SizedBox(height: 12),
                                          _buildAuthorityNoteCard(
                                            context,
                                            details,
                                          ),
                                        ],
                                        const SizedBox(height: 12),
                                        _buildVotingCard(context, details),
                                        const SizedBox(height: 12),
                                        _buildLocationCard(context, details),
                                        const SizedBox(height: 12),
                                        _buildHistoryCard(context, details),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
      ),
    );
  }

  bool _hasAuthorityNote(ReportDetails details) =>
      details.latestAuthorityNote != null &&
      details.latestAuthorityNote!.trim().isNotEmpty;

  Widget _buildHeaderCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    final sevColor = severityColorFor(details.severity, theme.brightness);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: sevColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    categoryIconFor(details.categoryId, details.categoryName),
                    size: 24,
                    color: sevColor,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        details.categoryName,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${details.zoneName != null ? '${details.zoneName} • ' : ''}Raportată la ${formatReportDate(details.createdAt)}${details.assignedInstitutionName != null ? ' • ${details.assignedInstitutionName}' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: [
                    HeatScoreBadge(heatScore: details.heatScore),
                    KeyedSubtree(
                      key: const Key('e7_status_chip'),
                      child: StatusPill(status: details.status),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            ReportLifecycleStepper(status: details.status),
            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _StatItem(
                  icon: Icons.warning_amber_rounded,
                  label: 'Gravitate',
                  value: severityLabelRo(details.severity),
                  color: sevColor,
                ),
                _StatItem(
                  key: const Key('e7_confirmations_chip'),
                  icon: Icons.thumb_up_outlined,
                  label: 'Confirmări',
                  value: '${details.confirmations}',
                  color: statusColorFor('Resolved', theme.brightness),
                ),
                _StatItem(
                  key: const Key('e7_denials_chip'),
                  icon: Icons.thumb_down_outlined,
                  label: 'Infirmări',
                  value: '${details.denials}',
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDescriptionCard(
    BuildContext context,
    ReportDetails details,
    ReportsService reportsService,
  ) {
    final theme = Theme.of(context);
    final photoUrl = details.photoPath != null
        ? reportsService.resolvePhotoUrl(details.photoPath!)
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Descrierea problemei',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              details.description,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
            if (photoUrl != null) ...[
              const SizedBox(height: 16),
              InkWell(
                key: const Key('e7_photo_zoom_trigger'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => showPhotoZoomDialog(context, photoUrl),
                child: Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        photoUrl,
                        height: 280,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          height: 120,
                          color: theme.colorScheme.surfaceContainerHighest,
                          alignment: Alignment.center,
                          child: const Text(
                            'Fotografia nu a putut fi încărcată.',
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.zoom_in_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Mărește',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLocationCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    final point = LatLng(details.latitude, details.longitude);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.location_on_outlined,
                  size: 19,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'Locație',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 210,
                child: Stack(
                  children: [
                    RepaintBoundary(
                      child: FlutterMap(
                        key: const Key('e7_mini_map'),
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: point,
                          initialZoom: 15.0,
                          backgroundColor: mapBackgroundColor(context),
                          interactionOptions: const InteractionOptions(
                            flags: InteractiveFlag.pinchZoom |
                                InteractiveFlag.drag,
                          ),
                        ),
                        children: [
                          if (!widget.disableNetworkTiles)
                            ...buildAdaptiveTileLayers(context),
                          MarkerLayer(
                            markers: [
                              Marker(
                                point: point,
                                width: 42,
                                height: 44,
                                alignment: Alignment.topCenter,
                                child: ReportPinMarker(report: details),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
                      child: IconButton.filledTonal(
                        key: const Key('e7_recenter_map_button'),
                        tooltip: 'Recentrează pe pin',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _mapController.move(point, 15.0),
                        icon: const Icon(Icons.my_location_rounded, size: 18),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${details.latitude.toStringAsFixed(5)}, ${details.longitude.toStringAsFixed(5)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton.icon(
                  key: const Key('e7_copy_coords_button'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () {
                    final coords =
                        '${details.latitude.toStringAsFixed(6)}, ${details.longitude.toStringAsFixed(6)}';
                    Clipboard.setData(ClipboardData(text: coords));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Coordonatele au fost copiate.'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: const Text('Copiază'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmailDispatchCard(
    BuildContext context,
    ReportEmailDispatchInfo dispatch,
  ) {
    final theme = Theme.of(context);
    final accent = Colors.amber.shade800;
    return Card(
      key: const Key('e7_email_dispatch_card'),
      color: accent.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.14 : 0.08,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: accent.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.forward_to_inbox_rounded, color: accent, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Transmisă automat prin email (${dispatch.zoneName})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Instituția responsabilă nu are încă un cont activ în platformă. Sesizarea anonimizată a fost trimisă către ${dispatch.recipientInstitution} (${dispatch.recipientEmail}) la ${formatReportDate(dispatch.sentAt)}.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthorityNoteCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    final institution = _latestInstitutionName(details);

    return Card(
      key: const Key('e7_authority_note_card'),
      color: theme.colorScheme.primary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.14 : 0.07,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: theme.colorScheme.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.account_balance_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    institution != null
                        ? 'Ultima notă oficială — $institution'
                        : 'Ultima notă oficială din partea autorității',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              details.latestAuthorityNote!,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVotingCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);

    Widget content;
    if (details.isOwnReport) {
      content = Row(
        key: const Key('e7_own_report_notice'),
        children: [
          Icon(Icons.info_outline_rounded, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Aceasta este propria ta sesizare — nu poți vota propriile sesizări.',
            ),
          ),
        ],
      );
    } else if (!details.isOpen) {
      content = Row(
        key: const Key('e7_closed_report_notice'),
        children: [
          Icon(
            Icons.lock_outline_rounded,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Sesizarea are starea „${details.statusLabelRo}” — votarea comunitară este închisă.',
            ),
          ),
        ],
      );
    } else if (details.currentUserVote != null) {
      final isConfirm = details.currentUserVote == 'Confirm';
      content = Row(
        key: const Key('e7_already_voted_notice'),
        children: [
          Icon(
            isConfirm ? Icons.check_circle_rounded : Icons.cancel_outlined,
            color: isConfirm
                ? statusColorFor('Resolved', theme.brightness)
                : severityColorFor(5, theme.brightness),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isConfirm
                  ? 'Ai confirmat deja această sesizare (+2 XP).'
                  : 'Ai infirmat deja această sesizare.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Problema persistă pe teren? Confirmă pentru a crește prioritatea (+2 XP) sau infirmă dacă nu mai este valabilă.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('vote_confirm_button'),
                onPressed: _isVoting ? null : () => _submitVote('Confirm'),
                icon: const Icon(Icons.thumb_up_alt_rounded, size: 18),
                label: const Text('Confirmă (+2 XP)'),
              ),
              OutlinedButton.icon(
                key: const Key('vote_deny_button'),
                onPressed: _isVoting ? null : () => _submitVote('Deny'),
                icon: const Icon(Icons.thumb_down_alt_outlined, size: 18),
                label: const Text('Infirmă'),
              ),
            ],
          ),
        ],
      );
    }

    return Card(
      key: const Key('e7_voting_section'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Validare comunitară',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            content,
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('e7_history_section'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Istoric acțiuni (${details.history.length})',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            ReportHistoryTimeline(history: details.history),
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatItem({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
