import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/theme/report_colors.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E8 — Profil cetățean: card full-width sus + grilă „Sesizările mele” (2 coloane pe desktop, 1 pe mobil).
class CitizenProfileTab extends StatelessWidget {
  final CitizenProfile? profile;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onRefresh;
  final ValueChanged<ReportItem>? onOpenReportDetails;

  const CitizenProfileTab({
    super.key,
    required this.profile,
    required this.isLoading,
    this.errorMessage,
    required this.onRefresh,
    this.onOpenReportDetails,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (isLoading && profile == null) {
      return const Center(child: CircularProgressIndicator());
    }

    if (errorMessage != null && profile == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              errorMessage!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: onRefresh,
              child: const Text('Reîncearcă'),
            ),
          ],
        ),
      );
    }

    final p = profile;
    if (p == null) {
      return const SizedBox.shrink();
    }
    final liveName = context.watch<AuthProvider>().user?.fullName ?? p.fullName;
    final reportsService = context.read<ReportsService>();

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: LayoutBuilder(
        builder: (ctx, constraints) {
          final isWide = constraints.maxWidth >= 940;
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildProfileCard(context, p, liveName, isWide),
                    const SizedBox(height: 20),
                    _buildMyReportsSection(context, p, reportsService, isWide),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildProfileCard(
    BuildContext context,
    CitizenProfile p,
    String liveName,
    bool isWide,
  ) {
    final theme = Theme.of(context);

    final statsSection = Row(
      mainAxisAlignment: MainAxisAlignment.spaceAround,
      children: [
        _StatTile(label: 'Sesizări', value: '${p.createdReportsCount}'),
        _StatTile(label: 'Confirmări', value: '${p.votesCount}'),
        _StatTile(label: 'Rezolvate', value: '${p.resolvedReportsCount}'),
      ],
    );

    final xpSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              '${p.xp} XP total',
              key: const Key('profile_xp_label'),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              '${p.xpInCurrentLevel} / 100 XP până la Nivel ${p.level + 1}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            key: const Key('profile_xp_bar'),
            value: p.levelProgress,
            minHeight: 11,
          ),
        ),
      ],
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 14,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: theme.colorScheme.primaryContainer,
                      child: Text(
                        liveName.isNotEmpty ? liveName[0].toUpperCase() : 'C',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 320),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            liveName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            p.email,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Chip(
                      key: const Key('profile_level_badge'),
                      avatar: const Icon(
                        Icons.military_tech_rounded,
                        color: Colors.amber,
                      ),
                      label: Text(
                        'Nivel ${p.level}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('profile_edit_account_button'),
                      onPressed: () async {
                        await context.push('/account');
                        onRefresh();
                      },
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('Editează datele contului'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Divider(),
            const SizedBox(height: 16),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 3, child: xpSection),
                  const SizedBox(width: 28),
                  Expanded(flex: 2, child: statsSection),
                ],
              )
            else ...[
              xpSection,
              const SizedBox(height: 16),
              statsSection,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMyReportsSection(
    BuildContext context,
    CitizenProfile p,
    ReportsService reportsService,
    bool isWide,
  ) {
    final theme = Theme.of(context);
    final reports = p.myReports;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Sesizările mele (${reports.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Reîncarcă profilul',
              onPressed: onRefresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (reports.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Nu ai trimis încă nicio sesizare. Apasă butonul „Raportează” pentru a adăuga prima problemă și a câștiga +10 XP.',
                textAlign: TextAlign.center,
              ),
            ),
          )
        else if (!isWide)
          Column(
            children: [
              for (var i = 0; i < reports.length; i++) ...[
                _buildMyReportCard(context, reports[i], reportsService),
                if (i < reports.length - 1) const SizedBox(height: 10),
              ],
            ],
          )
        else
          Column(
            children: [
              for (var rowIdx = 0;
                  rowIdx < (reports.length / 2).ceil();
                  rowIdx++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _buildMyReportCard(
                        context,
                        reports[rowIdx * 2],
                        reportsService,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: rowIdx * 2 + 1 < reports.length
                          ? _buildMyReportCard(
                              context,
                              reports[rowIdx * 2 + 1],
                              reportsService,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
                if (rowIdx < (reports.length / 2).ceil() - 1)
                  const SizedBox(height: 12),
              ],
            ],
          ),
      ],
    );
  }

  Widget _buildMyReportCard(
    BuildContext context,
    ReportItem report,
    ReportsService reportsService,
  ) {
    final theme = Theme.of(context);
    final sevColor = severityColorFor(report.severity, theme.brightness);
    final photoUrl = report.photoPath != null
        ? reportsService.resolvePhotoUrl(report.photoPath!)
        : null;

    return Card(
      key: Key('my_report_card_${report.id}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onOpenReportDetails != null
            ? onOpenReportDetails!(report)
            : showReportPreviewSheet(context, report),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (photoUrl != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(
                    photoUrl,
                    width: 68,
                    height: 68,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 68,
                      height: 68,
                      color: theme.colorScheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: const Icon(Icons.image_not_supported, size: 26),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ] else ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: sevColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    categoryIconFor(report.categoryId, report.categoryName),
                    size: 20,
                    color: sevColor,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            report.categoryName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusPill(status: report.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      report.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        HeatScoreBadge(
                          heatScore: report.heatScore,
                          compact: true,
                        ),
                        Text(
                          'Gravitate ${report.severity}/5 • ${report.confirmations} confirmări • ${formatReportDate(report.createdAt)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;

  const _StatTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: theme.colorScheme.primary,
          ),
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
