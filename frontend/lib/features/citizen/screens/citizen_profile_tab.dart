import 'package:material_ui/material_ui.dart';

import '../models/report_models.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E8 (Sprint 2 initial) — Profil cetățean cu Nivel, bară XP și „Sesizările mele”.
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

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 84),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: theme.colorScheme.primaryContainer,
                        child: Text(
                          p.fullName.isNotEmpty
                              ? p.fullName[0].toUpperCase()
                              : 'C',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: theme.colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.fullName,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              p.email,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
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
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                      minHeight: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _StatTile(
                        label: 'Sesizări',
                        value: '${p.createdReportsCount}',
                      ),
                      _StatTile(
                        label: 'Confirmări',
                        value: '${p.votesCount}',
                      ),
                      _StatTile(
                        label: 'Rezolvate',
                        value: '${p.resolvedReportsCount}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sesizările mele (${p.myReports.length})',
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
          if (p.myReports.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Nu ai trimis încă nicio sesizare. Apasă butonul „+” pentru a raporta prima problemă și a câștiga +10 XP!',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...p.myReports.map(
              (report) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  key: Key('my_report_card_${report.id}'),
                  child: ListTile(
                    title: Text(
                      report.categoryName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${report.description}\n${formatReportDate(report.createdAt)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    isThreeLine: true,
                    trailing: Chip(
                      label: Text(report.statusLabelRo),
                      visualDensity: VisualDensity.compact,
                      backgroundColor:
                          statusColor(report.status).withValues(alpha: 0.15),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        color: statusColor(report.status),
                      ),
                    ),
                    onTap: () => onOpenReportDetails != null
                        ? onOpenReportDetails!(report)
                        : showReportPreviewSheet(context, report),
                  ),
                ),
              ),
            ),
        ],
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
