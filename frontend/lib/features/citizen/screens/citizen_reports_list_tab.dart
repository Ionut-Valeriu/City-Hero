import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/report_colors.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E4 — Listă sesizări responsive (2 coloane pe desktop, 1 coloană pe mobil) cu filtre curate.
class CitizenReportsListTab extends StatelessWidget {
  final List<ReportItem> reports;
  final List<CategoryItem> categories;
  final bool isLoading;
  final bool hasLoadedOnce;
  final String? errorMessage;
  final TextEditingController searchController;
  final int? selectedCategoryId;
  final String? selectedStatus;
  final bool hideResolved;
  final String sortOrder;
  final ValueChanged<int?> onCategoryChanged;
  final ValueChanged<String?> onStatusChanged;
  final ValueChanged<bool> onHideResolvedChanged;
  final ValueChanged<String> onSortChanged;
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback onSearchSubmitted;
  final VoidCallback? onResetFilters;
  final VoidCallback onRefresh;
  final ValueChanged<ReportItem>? onOpenReportDetails;

  const CitizenReportsListTab({
    super.key,
    required this.reports,
    required this.categories,
    required this.isLoading,
    this.hasLoadedOnce = true,
    this.errorMessage,
    required this.searchController,
    required this.selectedCategoryId,
    required this.selectedStatus,
    required this.hideResolved,
    required this.sortOrder,
    required this.onCategoryChanged,
    required this.onStatusChanged,
    required this.onHideResolvedChanged,
    required this.onSortChanged,
    this.onSearchChanged,
    required this.onSearchSubmitted,
    this.onResetFilters,
    required this.onRefresh,
    this.onOpenReportDetails,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reportsService = context.read<ReportsService>();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ValueListenableBuilder<TextEditingValue>(
                          valueListenable: searchController,
                          builder: (_, value, _) => TextField(
                            key: const Key('list_search_field'),
                            controller: searchController,
                            decoration: InputDecoration(
                              hintText: 'Caută după descriere sau categorie...',
                              prefixIcon: const Icon(Icons.search),
                              isDense: true,
                              suffixIcon: value.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Șterge căutarea',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        searchController.clear();
                                        onSearchSubmitted();
                                      },
                                    )
                                  : null,
                            ),
                            onChanged: onSearchChanged,
                            onSubmitted: (_) => onSearchSubmitted(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Reîncarcă lista',
                        onPressed: onRefresh,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilterDropdown<int?>(
                          value: selectedCategoryId,
                          hint: 'Toate categoriile',
                          icon: Icons.category_outlined,
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Toate categoriile'),
                            ),
                            ...categories.map(
                              (c) => DropdownMenuItem<int?>(
                                value: c.id,
                                child: Text(c.name),
                              ),
                            ),
                          ],
                          onChanged: onCategoryChanged,
                        ),
                        FilterDropdown<String?>(
                          value: selectedStatus,
                          hint: 'Toate stările',
                          icon: Icons.flag_outlined,
                          items: const [
                            DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Toate stările'),
                            ),
                            DropdownMenuItem(
                              value: 'Registered',
                              child: Text('Înregistrată'),
                            ),
                            DropdownMenuItem(
                              value: 'InReview',
                              child: Text('În verificare'),
                            ),
                            DropdownMenuItem(
                              value: 'InProgress',
                              child: Text('În lucru'),
                            ),
                            DropdownMenuItem(
                              value: 'Resolved',
                              child: Text('Rezolvată'),
                            ),
                            DropdownMenuItem(
                              value: 'Rejected',
                              child: Text('Respinsă'),
                            ),
                            DropdownMenuItem(
                              value: 'Duplicate',
                              child: Text('Duplicat'),
                            ),
                          ],
                          onChanged: onStatusChanged,
                        ),
                        FilterDropdown<String>(
                          dropdownKey: const Key('list_sort_dropdown'),
                          value: sortOrder,
                          hint: 'Sortare',
                          icon: Icons.sort_rounded,
                          items: const [
                            DropdownMenuItem(
                              value: 'newest',
                              child: Text('Cele mai noi'),
                            ),
                            DropdownMenuItem(
                              value: 'oldest',
                              child: Text('Cele mai vechi'),
                            ),
                            DropdownMenuItem(
                              value: 'heat_desc',
                              child: Text('Heat Score (descrescător)'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) onSortChanged(v);
                          },
                        ),
                        FilterChip(
                          label: const Text('Ascunde închise'),
                          tooltip:
                              'Ascunde sesizările rezolvate, respinse și duplicate',
                          selected: hideResolved,
                          onSelected: onHideResolvedChanged,
                        ),
                        if (onResetFilters != null)
                          TextButton.icon(
                            key: const Key('list_reset_filters_button'),
                            onPressed: onResetFilters,
                            icon: const Icon(
                              Icons.filter_alt_off_outlined,
                              size: 18,
                            ),
                            label: const Text('Resetează'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          height: 2,
          child: isLoading && hasLoadedOnce
              ? const LinearProgressIndicator(minHeight: 2)
              : null,
        ),
        Expanded(
          child: isLoading && !hasLoadedOnce
              ? const Center(child: CircularProgressIndicator())
              : errorMessage != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            errorMessage!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: onRefresh,
                            child: const Text('Reîncearcă'),
                          ),
                        ],
                      ),
                    )
                  : reports.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.inbox_outlined,
                                  size: 42,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Nu există sesizări pentru filtrele selectate.',
                                  textAlign: TextAlign.center,
                                ),
                                if (onResetFilters != null) ...[
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: onResetFilters,
                                    icon: const Icon(
                                      Icons.filter_alt_off_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Resetează filtrele'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () async => onRefresh(),
                          child: LayoutBuilder(
                            builder: (ctx, constraints) {
                              final isWide = constraints.maxWidth >= 940;
                              if (!isWide) {
                                return ListView.separated(
                                  padding:
                                      const EdgeInsets.fromLTRB(12, 4, 12, 96),
                                  itemCount: reports.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (c, idx) => _buildReportCard(
                                    c,
                                    reports[idx],
                                    reportsService,
                                  ),
                                );
                              }

                              final rowCount = (reports.length / 2).ceil();
                              return Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1180,
                                  ),
                                  child: ListView.separated(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      4,
                                      12,
                                      96,
                                    ),
                                    itemCount: rowCount,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(height: 12),
                                    itemBuilder: (c, rowIdx) {
                                      final first = reports[rowIdx * 2];
                                      final secondIdx = rowIdx * 2 + 1;
                                      final second = secondIdx < reports.length
                                          ? reports[secondIdx]
                                          : null;
                                      return Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: _buildReportCard(
                                              c,
                                              first,
                                              reportsService,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: second != null
                                                ? _buildReportCard(
                                                    c,
                                                    second,
                                                    reportsService,
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildReportCard(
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
      key: Key('report_list_card_${report.id}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showReportPreviewSheet(
          context,
          report,
          onReportChanged: onRefresh,
          onOpenDetails: onOpenReportDetails != null
              ? () => onOpenReportDetails!(report)
              : null,
        ),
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
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Container(
                      width: 72,
                      height: 72,
                      color: theme.colorScheme.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: const Icon(Icons.image_not_supported, size: 28),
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
                    if (onOpenReportDetails != null) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          key: Key('report_details_btn_${report.id}'),
                          onPressed: () => onOpenReportDetails!(report),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 15),
                          label: const Text('Detalii și vot'),
                        ),
                      ),
                    ],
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
