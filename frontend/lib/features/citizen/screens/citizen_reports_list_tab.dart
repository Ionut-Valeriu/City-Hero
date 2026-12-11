import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E4 — Listă sesizări cu căutare, filtre categorie/stare și sortare după dată.
class CitizenReportsListTab extends StatelessWidget {
  final List<ReportItem> reports;
  final List<CategoryItem> categories;
  final bool isLoading;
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
  final VoidCallback onSearchSubmitted;
  final VoidCallback onRefresh;

  const CitizenReportsListTab({
    super.key,
    required this.reports,
    required this.categories,
    required this.isLoading,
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
    required this.onSearchSubmitted,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reportsService = context.read<ReportsService>();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('list_search_field'),
                      controller: searchController,
                      decoration: const InputDecoration(
                        hintText: 'Caută după descriere sau categorie...',
                        prefixIcon: Icon(Icons.search),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      onSubmitted: (_) => onSearchSubmitted(),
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
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    DropdownButton<int?>(
                      value: selectedCategoryId,
                      hint: const Text('Toate categoriile'),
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
                    const SizedBox(width: 12),
                    DropdownButton<String?>(
                      value: selectedStatus,
                      hint: const Text('Toate stările'),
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
                      ],
                      onChanged: onStatusChanged,
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<String>(
                      key: const Key('list_sort_dropdown'),
                      value: sortOrder,
                      items: const [
                        DropdownMenuItem(
                          value: 'newest',
                          child: Text('Cele mai noi'),
                        ),
                        DropdownMenuItem(
                          value: 'oldest',
                          child: Text('Cele mai vechi'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) onSortChanged(v);
                      },
                    ),
                    const SizedBox(width: 12),
                    FilterChip(
                      label: const Text('Ascunde rezolvate'),
                      selected: hideResolved,
                      onSelected: onHideResolvedChanged,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: isLoading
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
                      ? const Center(
                          child: Text(
                            'Nu există sesizări pentru filtrele selectate.',
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: () async => onRefresh(),
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(12, 6, 12, 84),
                            itemCount: reports.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (ctx, index) {
                              final report = reports[index];
                              final photoUrl = report.photoPath != null
                                  ? reportsService
                                      .resolvePhotoUrl(report.photoPath!)
                                  : null;

                              return Card(
                                key: Key('report_list_card_${report.id}'),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: () =>
                                      showReportPreviewSheet(context, report),
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (photoUrl != null) ...[
                                          ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            child: Image.network(
                                              photoUrl,
                                              width: 68,
                                              height: 68,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  const Icon(
                                                Icons.image_not_supported,
                                                size: 40,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                        ],
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      report.categoryName,
                                                      style: theme.textTheme
                                                          .titleSmall
                                                          ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                  Chip(
                                                    label: Text(
                                                      report.statusLabelRo,
                                                    ),
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    backgroundColor:
                                                        statusColor(
                                                      report.status,
                                                    ).withValues(alpha: 0.15),
                                                    labelStyle: TextStyle(
                                                      fontSize: 12,
                                                      color: statusColor(
                                                        report.status,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                report.description,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                'Gravitate ${report.severity}/5 • ${report.confirmations} confirmări • ${formatReportDate(report.createdAt)}',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                  color: theme.colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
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
}
