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
import '../../citizen/models/report_models.dart';
import '../../citizen/services/reports_service.dart';
import '../../citizen/widgets/report_preview_sheet.dart';
import '../widgets/update_status_modal.dart';

/// Screen E10 — Detalii sesizare pentru Autoritate (2-column responsive layout, stepper, map, istoric & E11).
class AuthorityReportDetailsScreen extends StatefulWidget {
  final int reportId;
  final bool disableNetworkTiles;

  const AuthorityReportDetailsScreen({
    super.key,
    required this.reportId,
    this.disableNetworkTiles = false,
  });

  @override
  State<AuthorityReportDetailsScreen> createState() =>
      _AuthorityReportDetailsScreenState();
}

class _AuthorityReportDetailsScreenState
    extends State<AuthorityReportDetailsScreen> {
  final _mapController = MapController();
  ReportDetails? _details;
  bool _isLoading = true;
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

  Future<void> _openUpdateStatusModal(ReportDetails details) async {
    final result = await showUpdateStatusModal(context, report: details);
    if (result != null && mounted) {
      setState(() {
        _details = result.report;
        _hasChanged = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.message)),
      );
    }
  }

  void _navigateBack() {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(_hasChanged);
    } else {
      context.go('/authority');
    }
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
        if (!didPop) _navigateBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const Key('e10_back_button'),
            tooltip: 'Înapoi la coadă',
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
                                                  _buildStatusActionCard(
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
                                        _buildStatusActionCard(
                                          context,
                                          details,
                                        ),
                                        const SizedBox(height: 12),
                                        _buildDescriptionCard(
                                          context,
                                          details,
                                          reportsService,
                                        ),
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
                        '${details.zoneName != null ? '${details.zoneName} • ' : ''}Raportată la ${formatReportDate(details.createdAt)} • Gravitate ${severityLabelRo(details.severity)} • +${details.confirmations} / -${details.denials} voturi',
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
                      key: const Key('e10_status_chip'),
                      child: StatusPill(status: details.status),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            ReportLifecycleStepper(status: details.status),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusActionCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    final allowed = details.allowedNextStatuses;

    return Card(
      key: const Key('e10_status_actions_card'),
      color: theme.colorScheme.primary.withValues(
        alpha: theme.brightness == Brightness.dark ? 0.12 : 0.06,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: theme.colorScheme.primary.withValues(alpha: 0.3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Gestionare stare',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (allowed.isNotEmpty) ...[
              Text(
                'Următorul pas permis: ${allowed.map(reportStatusLabelRo).join(', ')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                key: const Key('open_status_modal_button'),
                onPressed: () => _openUpdateStatusModal(details),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Actualizează starea'),
              ),
            ] else
              Text(
                'Sesizarea se află într-o stare finală (${details.statusLabelRo}). Nu mai sunt permise modificări.',
                key: const Key('e10_final_status_notice'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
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
              'Descrierea sesizării',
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
                key: const Key('e10_photo_zoom_trigger'),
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
                  'Locație pe hartă',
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
                        key: const Key('e10_mini_map'),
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
                        key: const Key('e10_recenter_map_button'),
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
                  key: const Key('e10_copy_coords_button'),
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

  Widget _buildHistoryCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('e10_history_section'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Istoric acțiuni și note oficiale (${details.history.length})',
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
