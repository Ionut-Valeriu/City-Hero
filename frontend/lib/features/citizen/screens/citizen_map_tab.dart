import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../models/report_models.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E3 — Hartă interactivă cu pin-uri OpenStreetMap, căutare, filtre și controale Zoom.
class CitizenMapTab extends StatefulWidget {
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
  State<CitizenMapTab> createState() => _CitizenMapTabState();
}

class _CitizenMapTabState extends State<CitizenMapTab> {
  final _mapController = MapController();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _zoomBy(double delta) {
    final cam = _mapController.camera;
    _mapController.move(cam.center, (cam.zoom + delta).clamp(5.0, 19.0));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initialCenter = widget.reports.isNotEmpty
        ? LatLng(widget.reports.first.latitude, widget.reports.first.longitude)
        : CitizenMapTab.defaultCenter;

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
                      controller: widget.searchController,
                      decoration: InputDecoration(
                        hintText: 'Caută sesizări...',
                        prefixIcon: const Icon(Icons.search),
                        isDense: true,
                        border: const OutlineInputBorder(),
                        suffixIcon: widget.searchController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () {
                                  widget.searchController.clear();
                                  widget.onSearchSubmitted();
                                },
                              )
                            : null,
                      ),
                      onSubmitted: (_) => widget.onSearchSubmitted(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Caută / Reîncarcă',
                    onPressed: widget.onRefresh,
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
                      value: widget.selectedCategoryId,
                      hint: const Text('Toate categoriile'),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Toate categoriile'),
                        ),
                        ...widget.categories.map(
                          (c) => DropdownMenuItem<int?>(
                            value: c.id,
                            child: Text(c.name),
                          ),
                        ),
                      ],
                      onChanged: widget.onCategoryChanged,
                    ),
                    const SizedBox(width: 12),
                    DropdownButton<String?>(
                      key: const Key('map_status_filter'),
                      value: widget.selectedStatus,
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
                      onChanged: widget.onStatusChanged,
                    ),
                    const SizedBox(width: 12),
                    FilterChip(
                      key: const Key('hide_resolved_chip'),
                      label: const Text('Ascunde rezolvate'),
                      selected: widget.hideResolved,
                      onSelected: widget.onHideResolvedChanged,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.errorMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              widget.errorMessage!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              RepaintBoundary(
                child: FlutterMap(
                  key: const Key('citizen_flutter_map'),
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: initialCenter,
                    initialZoom: 13.0,
                    minZoom: 5.0,
                    maxZoom: 19.0,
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
                      markers: widget.reports.map((report) {
                        return Marker(
                          point: LatLng(report.latitude, report.longitude),
                          width: 42,
                          height: 42,
                          child: GestureDetector(
                            key: Key('map_pin_${report.id}'),
                            onTap: () =>
                                showReportPreviewSheet(context, report),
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
              ),
              Positioned(
                right: 12,
                top: 12,
                child: Column(
                  children: [
                    IconButton.filledTonal(
                      key: const Key('map_zoom_in_button'),
                      tooltip: 'Apropie (Zoom +)',
                      onPressed: () => _zoomBy(1.0),
                      icon: const Icon(Icons.add),
                    ),
                    const SizedBox(height: 6),
                    IconButton.filledTonal(
                      key: const Key('map_zoom_out_button'),
                      tooltip: 'Depărtează (Zoom -)',
                      onPressed: () => _zoomBy(-1.0),
                      icon: const Icon(Icons.remove),
                    ),
                  ],
                ),
              ),
              if (widget.isLoading)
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
                            Flexible(
                              child: Text(
                                'Se încarcă sesizările...',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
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
                      '${widget.reports.length} sesizări pe hartă',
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
