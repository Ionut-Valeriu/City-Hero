import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/report_colors.dart';
import '../../../core/widgets/city_map_tiles.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../../../core/widgets/role_app_scaffold.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/duplicate_warning_dialog.dart';

/// Screen E5 — Raportare sesizare (GPS / manual pin, category, severity, description, photo + E6 modal).
class ReportIssueScreen extends StatefulWidget {
  final bool disableNetworkTiles;

  const ReportIssueScreen({
    super.key,
    this.disableNetworkTiles = false,
  });

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  static const LatLng _defaultPoint = LatLng(44.4268, 26.1025);

  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _mapController = MapController();
  final _imagePicker = ImagePicker();

  List<CategoryItem> _categories = [];
  List<CoverageZoneItem> _zones = [];
  ReportRoutingPreview? _routingPreview;
  int _routingRequestSeq = 0;
  bool _loadingCategories = true;
  int? _selectedCategoryId;
  int _severity = 3;
  LatLng _selectedPoint = _defaultPoint;
  bool _locatingGps = false;

  Uint8List? _photoBytes;
  String? _photoFileName;
  String? _photoContentType;

  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCategories());
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    setState(() {
      _loadingCategories = true;
      _errorMessage = null;
    });
    try {
      final service = context.read<ReportsService>();
      final cats = await service.getCategories();
      List<CoverageZoneItem> zones = const [];
      try {
        zones = await service.getZones();
      } catch (_) {
        // Zones overlay is optional in isolated widget tests.
      }
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _zones = zones;
        if (_selectedCategoryId == null && cats.isNotEmpty) {
          _selectedCategoryId = cats.first.id;
        }
      });
      _refreshRoutingPreview();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Nu s-au putut încărca categoriile.');
    } finally {
      if (mounted) setState(() => _loadingCategories = false);
    }
  }

  Future<void> _refreshRoutingPreview() async {
    final reqId = ++_routingRequestSeq;
    try {
      final preview = await context.read<ReportsService>().resolveRouting(
            latitude: _selectedPoint.latitude,
            longitude: _selectedPoint.longitude,
            categoryId: _selectedCategoryId,
          );
      if (!mounted || reqId != _routingRequestSeq) return;
      setState(() => _routingPreview = preview);
    } catch (_) {
      // Routing preview degrades gracefully when unavailable.
    }
  }

  Future<void> _detectGpsLocation() async {
    setState(() {
      _locatingGps = true;
      _errorMessage = null;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _errorMessage =
            'Serviciul de localizare (GPS) este dezactivat. Poți selecta manual pin-ul pe hartă.');
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        setState(() => _errorMessage =
            'Permisiunea de localizare a fost refuzată. Poți selecta manual pin-ul pe hartă.');
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      if (!mounted) return;
      final point = LatLng(pos.latitude, pos.longitude);
      setState(() {
        _selectedPoint = point;
        if (pos.accuracy > 500) {
          final km = (pos.accuracy / 1000).toStringAsFixed(1);
          _errorMessage =
              'Locația din browser are precizie redusă (~$km km, estimare pe IP fără cip GPS). Poți ajusta pin-ul manual pe hartă.';
        }
      });
      _mapController.move(point, pos.accuracy > 5000 ? 13.0 : 16.0);
      _refreshRoutingPreview();
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage =
          'Nu s-a putut determina locația GPS. Apasă pe hartă pentru a plasa pin-ul manual.');
    } finally {
      if (mounted) setState(() => _locatingGps = false);
    }
  }

  Future<void> _pickPhoto(ImageSource source) async {
    setState(() => _errorMessage = null);
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        if (!mounted) return;
        setState(() => _errorMessage =
            'Fotografia depășește dimensiunea maximă permisă de 5 MB.');
        return;
      }

      final lowerName = picked.name.toLowerCase();
      final isPng = lowerName.endsWith('.png') ||
          (picked.mimeType?.toLowerCase() == 'image/png');
      final fileName = picked.name.contains('.')
          ? picked.name
          : (isPng ? 'photo.png' : 'photo.jpg');

      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoFileName = fileName;
        _photoContentType = isPng ? 'image/png' : 'image/jpeg';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Nu s-a putut selecta fotografia.');
    }
  }

  Future<void> _submit({bool forceCreate = false, String? uploadedPhotoPath}) async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategoryId == null) {
      setState(() => _errorMessage = 'Selectați o categorie.');
      return;
    }

    setState(() => _submitting = true);
    final reportsService = context.read<ReportsService>();
    String? photoPath = uploadedPhotoPath;

    try {
      if (photoPath == null && _photoBytes != null && _photoFileName != null) {
        photoPath = await reportsService.uploadPhoto(
          bytes: _photoBytes!,
          fileName: _photoFileName!,
          contentType: _photoContentType,
        );
      }

      final result = await reportsService.createReport(
        categoryId: _selectedCategoryId!,
        description: _descriptionController.text,
        severity: _severity,
        latitude: _selectedPoint.latitude,
        longitude: _selectedPoint.longitude,
        photoPath: photoPath,
        forceCreate: forceCreate,
      );

      if (!mounted) return;
      await _finishWithResult(result);
    } on DuplicateWarningException catch (dup) {
      if (!mounted) return;
      setState(() => _submitting = false);

      final photoUrl = dup.warning.report.photoPath != null
          ? reportsService.resolvePhotoUrl(dup.warning.report.photoPath!)
          : null;

      final decision = await showDuplicateWarningDialog(
        context,
        warning: dup.warning,
        photoUrl: photoUrl,
      );

      if (!mounted) return;
      if (decision == DuplicateDecision.confirmExisting) {
        await _confirmNearby(dup.warning.report.id);
      } else if (decision == DuplicateDecision.createNew) {
        await _submit(forceCreate: true, uploadedPhotoPath: photoPath);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _errorMessage =
          'Nu s-a putut trimite sesizarea. Încercați din nou.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _confirmNearby(int reportId) async {
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final result = await context.read<ReportsService>().confirmReport(reportId);
      if (!mounted) return;
      await _finishWithResult(result);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _finishWithResult(CreateReportResult result) async {
    if (mounted && _submitting) {
      setState(() => _submitting = false);
    }

    if (result.leveledUp) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const Key('level_up_dialog'),
          icon: const Icon(Icons.emoji_events_rounded, size: 48, color: Colors.amber),
          title: Text('Ai atins nivelul ${result.currentLevel}!'),
          content: Text(
            'Felicitări! Ai acumulat ${result.currentXp} XP prin implicarea ta în comunitate.',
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

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message)),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return RoleAppScaffold(
      title: 'Raportează o problemă',
      compactTitle: 'Raportează',
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null) ...[
                    Container(
                      key: const Key('report_error_banner'),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(color: theme.colorScheme.onErrorContainer),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  // 1. Location picker (GPS + manual map tap)
                  Text(
                    '1. Locația problemei (GPS sau apasă pe hartă)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lat: ${_selectedPoint.latitude.toStringAsFixed(6)}, Lon: ${_selectedPoint.longitude.toStringAsFixed(6)}',
                          key: const Key('report_coords_label'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        key: const Key('detect_gps_button'),
                        onPressed: _locatingGps || _submitting
                            ? null
                            : _detectGpsLocation,
                        icon: _locatingGps
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location_rounded, size: 18),
                        label: const Text('Preia GPS'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 200,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Stack(
                        children: [
                          RepaintBoundary(
                            child: FlutterMap(
                              key: const Key('report_picker_map'),
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: _selectedPoint,
                                initialZoom: 16.0,
                                minZoom: 5.0,
                                maxZoom: 19.0,
                                backgroundColor: mapBackgroundColor(context),
                                onTap: (_, point) {
                                  setState(() => _selectedPoint = point);
                                  _refreshRoutingPreview();
                                },
                              ),
                              children: [
                                if (!widget.disableNetworkTiles)
                                  ...buildAdaptiveTileLayers(context),
                                if (_zones.isNotEmpty)
                                  buildSectorPolygonLayer(context, _zones),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: _selectedPoint,
                                      width: 44,
                                      height: 46,
                                      alignment: Alignment.topCenter,
                                      child: DraftPinMarker(
                                        key: const Key('e5_draft_pin_marker'),
                                        categoryId: _selectedCategoryId ?? 0,
                                        categoryName: _categories
                                                .where(
                                                  (c) =>
                                                      c.id ==
                                                      _selectedCategoryId,
                                                )
                                                .map((c) => c.name)
                                                .firstOrNull ??
                                            '',
                                        severity: _severity,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Column(
                              children: [
                                IconButton.filledTonal(
                                  key: const Key('e5_zoom_in_button'),
                                  tooltip: 'Apropie (Zoom +)',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    final cam = _mapController.camera;
                                    _mapController.move(
                                      cam.center,
                                      (cam.zoom + 1.0).clamp(5.0, 19.0),
                                    );
                                  },
                                  icon: const Icon(Icons.add),
                                ),
                                const SizedBox(height: 4),
                                IconButton.filledTonal(
                                  key: const Key('e5_zoom_out_button'),
                                  tooltip: 'Depărtează (Zoom -)',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    final cam = _mapController.camera;
                                    _mapController.move(
                                      cam.center,
                                      (cam.zoom - 1.0).clamp(5.0, 19.0),
                                    );
                                  },
                                  icon: const Icon(Icons.remove),
                                ),
                                const SizedBox(height: 4),
                                IconButton.filledTonal(
                                  tooltip: 'Centrează pe pin',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => _mapController.move(
                                    _selectedPoint,
                                    _mapController.camera.zoom,
                                  ),
                                  icon: const Icon(Icons.center_focus_strong),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_routingPreview != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      key: const Key('e5_routing_preview_banner'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: (_routingPreview!.hasRegisteredAuthority
                                ? theme.colorScheme.primary
                                : Colors.amber.shade800)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: (_routingPreview!.hasRegisteredAuthority
                                  ? theme.colorScheme.primary
                                  : Colors.amber.shade800)
                              .withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            _routingPreview!.hasRegisteredAuthority
                                ? Icons.account_balance_rounded
                                : Icons.forward_to_inbox_rounded,
                            size: 18,
                            color: _routingPreview!.hasRegisteredAuthority
                                ? theme.colorScheme.primary
                                : Colors.amber.shade800,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _routingPreview!.hasRegisteredAuthority
                                  ? '${_routingPreview!.zoneName != null ? 'Zonă: ${_routingPreview!.zoneName} • ' : ''}Va fi direcționată către ${_routingPreview!.assignedInstitutionName}.'
                                  : _routingPreview!.fallbackEmail != null
                                      ? '${_routingPreview!.zoneName != null ? 'Zonă: ${_routingPreview!.zoneName} • ' : ''}Instituția nu are cont activ — sesizarea va fi trimisă automat pe email către ${_routingPreview!.fallbackInstitutionName} (${_routingPreview!.fallbackEmail}).'
                                      : 'Locație în afara zonelor mapate — sesizarea va rămâne vizibilă pe hartă.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // 2. Category
                  Text(
                    '2. Categorie',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _loadingCategories
                      ? const LinearProgressIndicator()
                      : FormField<int>(
                          initialValue: _selectedCategoryId,
                          validator: (_) => _selectedCategoryId == null
                              ? 'Selectați o categorie.'
                              : null,
                          builder: (field) => FormSelectDropdown<int>(
                            fieldKey: const Key('report_category_dropdown'),
                            value: _selectedCategoryId,
                            placeholder: 'Selectați o categorie',
                            prefixIcon: Icons.category_outlined,
                            errorText: field.errorText,
                            items: _categories
                                .map(
                                  (c) => DropdownMenuItem<int>(
                                    value: c.id,
                                    child: Text(c.name),
                                  ),
                                )
                                .toList(),
                            onChanged: _submitting
                                ? null
                                : (v) {
                                    setState(() => _selectedCategoryId = v);
                                    field.didChange(v);
                                    _refreshRoutingPreview();
                                  },
                          ),
                        ),
                  const SizedBox(height: 12),
                  // 3. Severity (1..5)
                  Text(
                    '3. Gravitate (1–5)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: List.generate(5, (idx) {
                      final sev = idx + 1;
                      final sevColor =
                          severityColorFor(sev, theme.brightness);
                      final selected = _severity == sev;
                      return ChoiceChip(
                        key: Key('severity_chip_$sev'),
                        visualDensity: VisualDensity.compact,
                        label: Text(severityLabelRo(sev)),
                        selected: selected,
                        selectedColor: sevColor.withValues(alpha: 0.2),
                        side: selected
                            ? BorderSide(color: sevColor, width: 1.4)
                            : null,
                        onSelected: _submitting
                            ? null
                            : (_) => setState(() => _severity = sev),
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  // 4. Description
                  Text(
                    '4. Descriere (10–500 caractere)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    key: const Key('report_description_field'),
                    controller: _descriptionController,
                    maxLines: 3,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText:
                          'Descrieți pe scurt problema observată și reperele din zonă...',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.length < 10) {
                        return 'Descrierea trebuie să aibă cel puțin 10 caractere.';
                      }
                      if (trimmed.length > 500) {
                        return 'Descrierea nu poate depăși 500 de caractere.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  // 5. Photo upload (optional)
                  Text(
                    '5. Fotografie (opțional, JPG/PNG, max 5 MB)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      if (!kIsWeb)
                        OutlinedButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => _pickPhoto(ImageSource.camera),
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: const Text('Fă o poză'),
                        ),
                      OutlinedButton.icon(
                        key: const Key('pick_photo_button'),
                        onPressed: _submitting
                            ? null
                            : () => _pickPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Alege din galerie / fișiere'),
                      ),
                      if (_photoBytes != null)
                        TextButton.icon(
                          onPressed: _submitting
                              ? null
                              : () => setState(() {
                                    _photoBytes = null;
                                    _photoFileName = null;
                                    _photoContentType = null;
                                  }),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Elimină poza'),
                        ),
                    ],
                  ),
                  if (_photoBytes != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        _photoBytes!,
                        height: 150,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _submitting
                              ? null
                              : () => Navigator.of(context).pop(false),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('Anulează'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          key: const Key('report_submit_button'),
                          onPressed: _submitting ? null : () => _submit(),
                          icon: _submitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.send_rounded),
                          label: const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('Trimite sesizarea'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
