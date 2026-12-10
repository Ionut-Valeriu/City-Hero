import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/report_models.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E3 — Hartă interactivă cu pin-uri OpenStreetMap, căutare și filtre.
class CitizenMapTab extends StatelessWidget {
  static const LatLng defaultCenter = LatLng(44.4268, 26.1025);

  final List<ReportItem> reports;
  final List<CategoryItem> categories;
  final bool isLoading;
  final String? errorMessage;
  final TextEditingController searchController;
  final int? selectedCategoryId;
  final String? selectedStatus;
  final bool hideResolved;
  final ValueChanged<int?> onCategoryChanged;
  final ValueChanged<String?> onStatusChanged;
  final ValueChanged<bool> onHideResolvedChanged;
  final VoidCallback onSearchSubmitted;
  final VoidCallback onRefresh;
  final bool disableNetworkTiles;

  const CitizenMapTab({
    super.key,
    required this.reports,
    required this.categories,
    required this.isLoading,
    this.errorMessage,
    required this.searchController,
    required this.selectedCategoryId,
    required this.selectedStatus,
    required this.hideResolved,
    required this.onCategoryChanged,
    required this.onStatusChanged,
    required this.onHideResolvedChanged,
    required this.onSearchSubmitted,
    required this.onRefresh,
    this.disableNetworkTiles = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initialCenter = reports.isNotEmpty
        ? LatLng(reports.first.latitude, reports.first.longitude)
        : defaultCenter;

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
                      key: const Key('map_search_field'),
                      controller: searchController,
                      decoration: InputDecoration(
                        hintText: 'Caută sesizări...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: const OutlineInputBorder(),
                        suffixIcon: searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  searchController.clear();
                                  onSearchSubmitted();
                                },
                              )
                            : null,
                      ),
                      onSubmitted: (_) => onSearchSubmitted(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Caută / Reîncarcă',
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
                      key: const Key('map_category_filter'),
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
                      key: const Key('map_status_filter'),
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
                    FilterChip(
                      key: const Key('hide_resolved_chip'),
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
        if (errorMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              errorMessage!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              FlutterMap(
                key: const Key('citizen_flutter_map'),
                options: MapOptions(
                  initialCenter: initialCenter,
                  initialZoom: 13.0,
                ),
                children: [
                  if (!disableNetworkTiles)
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'ro.cityhero.app',
                    ),
                  MarkerLayer(
                    markers: reports.map((report) {
                      return Marker(
                        point: LatLng(report.latitude, report.longitude),
                        width: 42,
                        height: 42,
                        child: GestureDetector(
                          key: Key('map_pin_${report.id}'),
                          onTap: () => showReportPreviewSheet(context, report),
                          child: Tooltip(
                            message:
                                '${report.categoryName}: ${report.description}',
                            child: Icon(
                              Icons.location_pin,
                              size: 40,
                              color: pinColor(report),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
              if (isLoading)
                const Positioned(
                  top: 8,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Card(
                      child: Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 8),
                            Text('Se încarcă sesizările...'),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 12,
                bottom: 12,
                child: Card(
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text(
                      '${reports.length} sesizări pe hartă',
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
