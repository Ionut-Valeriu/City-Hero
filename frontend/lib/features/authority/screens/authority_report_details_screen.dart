import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/widgets/report_history_timeline.dart';
import '../../citizen/models/report_models.dart';
import '../../citizen/services/reports_service.dart';
import '../../citizen/widgets/report_preview_sheet.dart';
import '../widgets/update_status_modal.dart';

/// Screen E10 — Detalii sesizare pentru Autoritate (hartă, foto, Heat Score, istoric & buton E11).
class AuthorityReportDetailsScreen extends StatefulWidget {
  final int reportId;
  final ReportItem? initialReport;
  final bool disableNetworkTiles;

  const AuthorityReportDetailsScreen({
    super.key,
    required this.reportId,
    this.initialReport,
    this.disableNetworkTiles = false,
  });

  @override
  State<AuthorityReportDetailsScreen> createState() =>
      _AuthorityReportDetailsScreenState();
}

class _AuthorityReportDetailsScreenState
    extends State<AuthorityReportDetailsScreen> {
  ReportDetails? _details;
  bool _isLoading = true;
  bool _hasChanged = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDetails());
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
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(_hasChanged);
    } else {
      context.go('/authority');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
          title: Text('Sesizare #${widget.reportId} — Autoritate (E10)'),
          actions: [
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
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 920),
                            child: ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                _buildStatusActionCard(context, details),
                                const SizedBox(height: 12),
                                _buildDetailsCard(
                                  context,
                                  details,
                                  reportsService,
                                ),
                                const SizedBox(height: 12),
                                _buildHistoryCard(context, details),
                              ],
                            ),
                          ),
                        ),
                      ),
      ),
    );
  }

  Widget _buildStatusActionCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    final allowed = details.allowedNextStatuses;

    return Card(
      key: const Key('e10_status_actions_card'),
      color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 16,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Stare curentă: ',
                      style: theme.textTheme.titleSmall,
                    ),
                    Chip(
                      key: const Key('e10_status_chip'),
                      label: Text(details.statusLabelRo),
                      visualDensity: VisualDensity.compact,
                      backgroundColor:
                          statusColor(details.status).withValues(alpha: 0.16),
                      labelStyle: TextStyle(
                        color: statusColor(details.status),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (allowed.isNotEmpty)
                  Text(
                    'Tranziții permise: ${allowed.map(reportStatusLabelRo).join(', ')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Text(
                    'Sesizarea se află într-o stare finală. Nu mai sunt permise modificări.',
                    key: const Key('e10_final_status_notice'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (allowed.isNotEmpty)
              FilledButton.icon(
                key: const Key('open_status_modal_button'),
                onPressed: () => _openUpdateStatusModal(details),
                icon: const Icon(Icons.edit_note_rounded),
                label: const Text('Actualizează starea'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsCard(
    BuildContext context,
    ReportDetails details,
    ReportsService reportsService,
  ) {
    final theme = Theme.of(context);
    final photoUrl = details.photoPath != null
        ? reportsService.resolvePhotoUrl(details.photoPath!)
        : null;
    final point = LatLng(details.latitude, details.longitude);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              details.categoryName,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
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
                  label: Text(
                    'Heat Score: ${details.heatScore}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Chip(
                  avatar: const Icon(Icons.warning_amber_rounded, size: 18),
                  label: Text('Gravitate: ${severityLabelRo(details.severity)}'),
                ),
                Chip(
                  avatar: const Icon(Icons.thumb_up_outlined, size: 18),
                  label: Text('${details.confirmations} confirmări'),
                ),
                Chip(
                  avatar: const Icon(Icons.thumb_down_outlined, size: 18),
                  label: Text('${details.denials} infirmări'),
                ),
                Chip(
                  avatar: const Icon(Icons.schedule_outlined, size: 18),
                  label: Text(formatReportDate(details.createdAt)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              details.description,
              style: theme.textTheme.bodyLarge,
            ),
            if (photoUrl != null) ...[
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  photoUrl,
                  height: 260,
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
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 200,
                child: FlutterMap(
                  key: const Key('e10_mini_map'),
                  options: MapOptions(
                    initialCenter: point,
                    initialZoom: 15.0,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                    ),
                  ),
                  children: [
                    if (!widget.disableNetworkTiles)
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'ro.cityhero.app',
                        maxNativeZoom: 19,
                        panBuffer: 0,
                      ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: point,
                          width: 40,
                          height: 40,
                          child: Icon(
                            Icons.location_pin,
                            size: 38,
                            color: pinColor(details),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Coordonate: ${details.latitude.toStringAsFixed(5)}, ${details.longitude.toStringAsFixed(5)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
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
        padding: const EdgeInsets.all(16),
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
