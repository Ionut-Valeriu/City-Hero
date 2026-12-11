import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/widgets/report_history_timeline.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E7 — Detalii sesizare pentru cetățeni (GDPR-anonim, vot Confirmă/Infirmă, notă autoritate & istoric).
class ReportDetailsScreen extends StatefulWidget {
  final int reportId;
  final ReportItem? initialReport;
  final bool disableNetworkTiles;

  const ReportDetailsScreen({
    super.key,
    required this.reportId,
    this.initialReport,
    this.disableNetworkTiles = false,
  });

  @override
  State<ReportDetailsScreen> createState() => _ReportDetailsScreenState();
}

class _ReportDetailsScreenState extends State<ReportDetailsScreen> {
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
          title: Text('Detalii sesizare #${widget.reportId} (E7)'),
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
                            constraints: const BoxConstraints(maxWidth: 840),
                            child: ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                _buildMainCard(context, details, reportsService),
                                if (details.latestAuthorityNote != null &&
                                    details.latestAuthorityNote!
                                        .trim()
                                        .isNotEmpty) ...[
                                  const SizedBox(height: 12),
                                  _buildAuthorityNoteCard(context, details),
                                ],
                                const SizedBox(height: 12),
                                _buildVotingCard(context, details),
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

  Widget _buildMainCard(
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    details.categoryName,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Chip(
                  key: const Key('e7_status_chip'),
                  label: Text(details.statusLabelRo),
                  backgroundColor:
                      statusColor(details.status).withValues(alpha: 0.15),
                  labelStyle: TextStyle(
                    color: statusColor(details.status),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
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
                  label: Text('Heat Score: ${details.heatScore}'),
                ),
                Chip(
                  avatar: const Icon(Icons.warning_amber_rounded, size: 18),
                  label: Text('Gravitate: ${severityLabelRo(details.severity)}'),
                ),
                Chip(
                  key: const Key('e7_confirmations_chip'),
                  avatar: const Icon(Icons.thumb_up_outlined, size: 18),
                  label: Text('${details.confirmations} confirmări'),
                ),
                Chip(
                  key: const Key('e7_denials_chip'),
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
                height: 180,
                child: FlutterMap(
                  key: const Key('e7_mini_map'),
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

  Widget _buildAuthorityNoteCard(BuildContext context, ReportDetails details) {
    final theme = Theme.of(context);
    final institution = _latestInstitutionName(details);

    return Card(
      key: const Key('e7_authority_note_card'),
      color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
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
              style: theme.textTheme.bodyMedium,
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
            isConfirm
                ? Icons.check_circle_rounded
                : Icons.cancel_outlined,
            color: isConfirm ? Colors.green.shade700 : Colors.red.shade700,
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('vote_confirm_button'),
                onPressed: _isVoting ? null : () => _submitVote('Confirm'),
                icon: const Icon(Icons.thumb_up_alt_rounded),
                label: const Text('Confirmă (+2 XP)'),
              ),
              OutlinedButton.icon(
                key: const Key('vote_deny_button'),
                onPressed: _isVoting ? null : () => _submitVote('Deny'),
                icon: const Icon(Icons.thumb_down_alt_outlined),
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
        padding: const EdgeInsets.all(16),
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
