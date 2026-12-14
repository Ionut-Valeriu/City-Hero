import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/report_colors.dart';
import '../../../core/widgets/city_health_bar.dart';
import '../../../core/widgets/city_map_tiles.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../models/report_models.dart';
import '../widgets/report_preview_sheet.dart';

/// Screen E3 — Hartă interactivă cu pin-uri OpenStreetMap, indicator City Health, căutare, filtre și controale Zoom.
class CitizenMapTab extends StatefulWidget {
  static const LatLng defaultCenter = LatLng(44.4268, 26.1025);

  final List<ReportItem> reports;
  final List<CategoryItem> categories;
  final List<CoverageZoneItem> zones;
  final CityHealthInfo? cityHealth;
  final bool isLoadingCityHealth;
  final bool isLoading;
  final bool hasLoadedOnce;
  final String? errorMessage;
  final TextEditingController searchController;
  final int? selectedCategoryId;
  final String? selectedStatus;
  final bool hideResolved;
  final ValueChanged<int?> onCategoryChanged;
  final ValueChanged<String?> onStatusChanged;
  final ValueChanged<bool> onHideResolvedChanged;
  final ValueChanged<String>? onSearchChanged;
  final VoidCallback onSearchSubmitted;
  final VoidCallback? onResetFilters;
  final VoidCallback onRefresh;
  final ValueChanged<ReportItem>? onOpenReportDetails;
  final bool disableNetworkTiles;

  const CitizenMapTab({
    super.key,
    required this.reports,
    required this.categories,
    this.zones = const [],
    this.cityHealth,
    this.isLoadingCityHealth = false,
    required this.isLoading,
    this.hasLoadedOnce = true,
    this.errorMessage,
    required this.searchController,
    required this.selectedCategoryId,
    required this.selectedStatus,
    required this.hideResolved,
    required this.onCategoryChanged,
    required this.onStatusChanged,
    required this.onHideResolvedChanged,
    this.onSearchChanged,
    required this.onSearchSubmitted,
    this.onResetFilters,
    required this.onRefresh,
    this.onOpenReportDetails,
    this.disableNetworkTiles = false,
  });

  @override
  State<CitizenMapTab> createState() => _CitizenMapTabState();
}

class _CitizenMapTabState extends State<CitizenMapTab> {
  final _mapController = MapController();
  bool _showLegend = false;
  bool _showSectors = true;

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  void _zoomBy(double delta) {
    final cam = _mapController.camera;
    _mapController.move(cam.center, (cam.zoom + delta).clamp(5.0, 19.0));
  }

  void _recenter(LatLng target) {
    _mapController.move(target, 13.0);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final initialCenter = widget.reports.isNotEmpty
        ? LatLng(widget.reports.first.latitude, widget.reports.first.longitude)
        : CitizenMapTab.defaultCenter;

    return Column(
      children: [
        CityHealthBar(
          cityHealth: widget.cityHealth,
          isLoading: widget.isLoadingCityHealth,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: ValueListenableBuilder<TextEditingValue>(
                      valueListenable: widget.searchController,
                      builder: (_, value, _) => TextField(
                        key: const Key('map_search_field'),
                        controller: widget.searchController,
                        decoration: InputDecoration(
                          hintText: 'Caută sesizări...',
                          prefixIcon: const Icon(Icons.search),
                          isDense: true,
                          border: const OutlineInputBorder(),
                          suffixIcon: value.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Șterge căutarea',
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    widget.searchController.clear();
                                    widget.onSearchSubmitted();
                                  },
                                )
                              : null,
                        ),
                        onChanged: widget.onSearchChanged,
                        onSubmitted: (_) => widget.onSearchSubmitted(),
                      ),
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
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterDropdown<int?>(
                      dropdownKey: const Key('map_category_filter'),
                      value: widget.selectedCategoryId,
                      hint: 'Toate categoriile',
                      icon: Icons.category_outlined,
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
                    FilterDropdown<String?>(
                      dropdownKey: const Key('map_status_filter'),
                      value: widget.selectedStatus,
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
                      onChanged: widget.onStatusChanged,
                    ),
                    FilterChip(
                      key: const Key('hide_resolved_chip'),
                      label: const Text('Ascunde închise'),
                      tooltip:
                          'Ascunde sesizările rezolvate, respinse și duplicate',
                      selected: widget.hideResolved,
                      onSelected: widget.onHideResolvedChanged,
                    ),
                    if (widget.onResetFilters != null)
                      TextButton.icon(
                        key: const Key('map_reset_filters_button'),
                        onPressed: widget.onResetFilters,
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
                    backgroundColor: mapBackgroundColor(context),
                  ),
                  children: [
                    if (!widget.disableNetworkTiles)
                      ...buildAdaptiveTileLayers(context),
                    if (_showSectors && widget.zones.isNotEmpty)
                      buildSectorPolygonLayer(context, widget.zones),
                    MarkerLayer(
                      markers: widget.reports.map((report) {
                        final shortDesc = report.description.length > 75
                            ? '${report.description.substring(0, 75)}…'
                            : report.description;
                        return Marker(
                          point: LatLng(report.latitude, report.longitude),
                          width: 42,
                          height: 44,
                          alignment: Alignment.topCenter,
                          child: Tooltip(
                            waitDuration: const Duration(milliseconds: 120),
                            preferBelow: false,
                            verticalOffset: 24,
                            message:
                                '${report.categoryName} • ${report.statusLabelRo} (Heat ${report.heatScore})\n$shortDesc',
                            child: MouseRegion(
                              cursor: SystemMouseCursors.click,
                              child: GestureDetector(
                                key: Key('map_pin_${report.id}'),
                                onTap: () => showReportPreviewSheet(
                                  context,
                                  report,
                                  onReportChanged: widget.onRefresh,
                                  onOpenDetails:
                                      widget.onOpenReportDetails != null
                                          ? () =>
                                              widget.onOpenReportDetails!(report)
                                          : null,
                                ),
                                child: ReportPinMarker(report: report),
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
                    const SizedBox(height: 6),
                    IconButton.filledTonal(
                      key: const Key('map_recenter_button'),
                      tooltip: 'Recentrează harta',
                      onPressed: () => _recenter(initialCenter),
                      icon: const Icon(Icons.my_location_rounded, size: 20),
                    ),
                    const SizedBox(height: 6),
                    if (widget.zones.isNotEmpty) ...[
                      IconButton.filledTonal(
                        key: const Key('map_sectors_toggle_button'),
                        tooltip: _showSectors
                            ? 'Ascunde sectoarele'
                            : 'Afișează sectoarele Bucureștiului',
                        onPressed: () =>
                            setState(() => _showSectors = !_showSectors),
                        icon: Icon(
                          _showSectors
                              ? Icons.layers_rounded
                              : Icons.layers_outlined,
                          size: 20,
                        ),
                      ),
                      const SizedBox(height: 6),
                    ],
                    IconButton.filledTonal(
                      key: const Key('map_legend_toggle_button'),
                      tooltip: _showLegend
                          ? 'Ascunde legenda pin-urilor'
                          : 'Afișează legenda pin-urilor',
                      onPressed: () =>
                          setState(() => _showLegend = !_showLegend),
                      icon: Icon(
                        _showLegend
                            ? Icons.close_rounded
                            : Icons.info_outline_rounded,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
              if (_showLegend)
                Positioned(
                  right: 64,
                  top: 12,
                  child: Card(
                    key: const Key('map_legend_card'),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Legendă pin-uri',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          _LegendRow(
                            color: severityColorFor(5),
                            label: 'Gravitate 5 (critică)',
                          ),
                          _LegendRow(
                            color: severityColorFor(4),
                            label: 'Gravitate 4 (ridicată)',
                          ),
                          _LegendRow(
                            color: severityColorFor(3),
                            label: 'Gravitate 3 (medie)',
                          ),
                          _LegendRow(
                            color: severityColorFor(2),
                            label: 'Gravitate 1–2 (scăzută)',
                          ),
                          _LegendRow(
                            color: statusColorFor('Resolved'),
                            label: 'Rezolvată',
                          ),
                          _LegendRow(
                            color: statusColorFor('Rejected'),
                            label: 'Respinsă / Duplicat',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (!widget.isLoading &&
                  widget.hasLoadedOnce &&
                  widget.errorMessage == null &&
                  widget.reports.isEmpty &&
                  widget.onResetFilters != null)
                Positioned(
                  top: 12,
                  left: 12,
                  right: 64,
                  child: Center(
                    child: Card(
                      key: const Key('map_empty_filters_banner'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const Text(
                              'Nicio sesizare pentru filtrele selectate.',
                            ),
                            TextButton(
                              onPressed: widget.onResetFilters,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: const Text('Resetează'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (widget.isLoading)
                const Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(minHeight: 2.5),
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

class _LegendRow extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendRow({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.location_pin, size: 16, color: color),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}
