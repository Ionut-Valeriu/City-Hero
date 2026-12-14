import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/auth/auth_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/report_colors.dart';
import '../../../core/widgets/city_health_bar.dart';
import '../../../core/widgets/filter_dropdown.dart';
import '../../../core/widgets/role_app_scaffold.dart';
import '../../citizen/models/report_models.dart';
import '../../citizen/services/reports_service.dart';
import '../../citizen/widgets/report_preview_sheet.dart';
import 'authority_report_details_screen.dart';

/// Screen E9 — Panou Autoritate: coadă prioritizată după Heat Score, filtre, paginare și indicator City Health.
class AuthorityHomeShell extends StatefulWidget {
  final bool disableNetworkTiles;

  const AuthorityHomeShell({
    super.key,
    this.disableNetworkTiles = false,
  });

  @override
  State<AuthorityHomeShell> createState() => _AuthorityHomeShellState();
}

class _AuthorityHomeShellState extends State<AuthorityHomeShell> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  List<CategoryItem> _categories = [];
  List<ReportItem> _reports = [];
  CityHealthInfo? _cityHealth;
  AuthorityCoverageInfo? _coverage;

  int? _selectedCategoryId;
  String? _selectedStatus;
  bool _hideResolved = true;
  String _sortOrder = 'heat_desc';
  String _scope = 'assigned';
  int _page = 1;
  static const int _pageSize = 20;
  int _totalCount = 0;
  int _totalPages = 1;

  bool _loadingReports = true;
  bool _hasLoadedReportsOnce = false;
  int _reportsRequestSeq = 0;
  bool _loadingCityHealth = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) _loadReports(targetPage: 1);
    });
  }

  void _applyQuickFilter({String? status, required bool hideResolved}) {
    setState(() {
      _selectedStatus = status;
      _hideResolved = hideResolved;
    });
    _loadReports(targetPage: 1);
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadCategories(),
      _loadCoverage(),
      _loadCityHealth(),
      _loadReports(),
    ]);
  }

  Future<void> _loadCoverage() async {
    try {
      final cov = await context.read<ReportsService>().getAuthorityCoverage();
      if (!mounted) return;
      setState(() => _coverage = cov);
    } catch (_) {
      // Optional coverage banner degrades gracefully.
    }
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await context.read<ReportsService>().getCategories();
      if (!mounted) return;
      setState(() => _categories = cats);
    } catch (_) {
      // Categories filter remains optional if call fails.
    }
  }

  Future<void> _loadCityHealth() async {
    setState(() => _loadingCityHealth = true);
    try {
      final health = await context.read<ReportsService>().getCityHealth();
      if (!mounted) return;
      setState(() => _cityHealth = health);
    } catch (_) {
      // City Health degrades gracefully.
    } finally {
      if (mounted) setState(() => _loadingCityHealth = false);
    }
  }

  Future<void> _loadReports({int? targetPage}) async {
    final reqId = ++_reportsRequestSeq;
    final pageToLoad = targetPage ?? _page;
    setState(() {
      _loadingReports = true;
      _errorMessage = null;
      _page = pageToLoad;
    });

    try {
      final result = await context.read<ReportsService>().getAuthorityReports(
            search: _searchController.text,
            categoryId: _selectedCategoryId,
            status: _selectedStatus,
            hideResolved: _hideResolved,
            sort: _sortOrder,
            page: pageToLoad,
            pageSize: _pageSize,
            scope: _scope,
          );
      if (!mounted || reqId != _reportsRequestSeq) return;
      final visibleItems = _hideResolved
          ? result.items.where((r) => isOpenReportStatus(r.status)).toList()
          : result.items;
      final hiddenOnPage = result.items.length - visibleItems.length;
      final adjustedTotal = (result.totalCount - hiddenOnPage)
          .clamp(visibleItems.length, result.totalCount);
      setState(() {
        _reports = visibleItems;
        _totalCount = adjustedTotal;
        _page = result.page;
        _totalPages = result.totalPages < 1 ? 1 : result.totalPages;
        _hasLoadedReportsOnce = true;
      });
    } on ApiException catch (e) {
      if (!mounted || reqId != _reportsRequestSeq) return;
      setState(() {
        _errorMessage = e.message;
        _hasLoadedReportsOnce = true;
      });
    } catch (_) {
      if (!mounted || reqId != _reportsRequestSeq) return;
      setState(() {
        _errorMessage =
            'Nu s-a putut încărca lista prioritizată de sesizări.';
        _hasLoadedReportsOnce = true;
      });
    } finally {
      if (mounted && reqId == _reportsRequestSeq) {
        setState(() => _loadingReports = false);
      }
    }
  }

  bool get _hasActiveFilters =>
      _searchController.text.trim().isNotEmpty ||
      _selectedCategoryId != null ||
      _selectedStatus != null ||
      !_hideResolved ||
      _sortOrder != 'heat_desc';

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _selectedCategoryId = null;
      _selectedStatus = null;
      _hideResolved = true;
      _sortOrder = 'heat_desc';
    });
    _loadReports(targetPage: 1);
  }

  Future<void> _openReportDetails(ReportItem report) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AuthorityReportDetailsScreen(
          reportId: report.id,
          disableNetworkTiles: widget.disableNetworkTiles,
        ),
      ),
    );
    if (changed == true && mounted) {
      await Future.wait([_loadReports(), _loadCityHealth()]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final theme = Theme.of(context);
    final institutionLabel =
        user?.institutionName ?? 'Panou Autoritate';

    return RoleAppScaffold(
      title: 'CityHero — Panou Autoritate',
      compactTitle: 'Autoritate',
      actions: [
        IconButton(
          key: const Key('authority_refresh_button'),
          tooltip: 'Reîncarcă',
          onPressed: _loadingReports
              ? null
              : () {
                  _loadReports();
                  _loadCityHealth();
                },
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Icon(
                  Icons.account_balance_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    institutionLabel,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(
                  '$_totalCount sesizări',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (_coverage != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    Icons.map_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  Text(
                    'Arie: ${_coverage!.summaryLabel}',
                    key: const Key('authority_coverage_label'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (_coverage!.isRestricted) ...[
                    ChoiceChip(
                      key: const Key('authority_scope_assigned_chip'),
                      label: const Text('Aria mea'),
                      visualDensity: VisualDensity.compact,
                      selected: _scope == 'assigned',
                      onSelected: (_) {
                        if (_scope != 'assigned') {
                          setState(() => _scope = 'assigned');
                          _loadReports(targetPage: 1);
                        }
                      },
                    ),
                    ChoiceChip(
                      key: const Key('authority_scope_all_chip'),
                      label: const Text('Tot orașul'),
                      visualDensity: VisualDensity.compact,
                      selected: _scope == 'all',
                      onSelected: (_) {
                        if (_scope != 'all') {
                          setState(() => _scope = 'all');
                          _loadReports(targetPage: 1);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          CityHealthBar(
            cityHealth: _cityHealth,
            isLoading: _loadingCityHealth,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          ),
          _buildFiltersBar(context),
          SizedBox(
            height: 2,
            child: _loadingReports && _hasLoadedReportsOnce
                ? const LinearProgressIndicator(minHeight: 2)
                : null,
          ),
          Expanded(
            child: _loadingReports && !_hasLoadedReportsOnce
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style:
                                    TextStyle(color: theme.colorScheme.error),
                              ),
                              const SizedBox(height: 12),
                              OutlinedButton(
                                onPressed: _loadReports,
                                child: const Text('Reîncearcă'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _reports.isEmpty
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
                                  Text(
                                    'Nu există sesizări pentru filtrele selectate.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (_hasActiveFilters) ...[
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: _resetFilters,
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
                        : LayoutBuilder(
                            builder: (ctx, constraints) {
                              if (constraints.maxWidth >= 820) {
                                return _buildDataTable(ctx);
                              }
                              return _buildCompactCards(ctx);
                            },
                          ),
          ),
          _buildPaginationFooter(context),
        ],
      ),
    );
  }

  Widget _buildFiltersBar(BuildContext context) {
    final isActivePreset = _selectedStatus == null && _hideResolved;
    final isAllPreset = _selectedStatus == null && !_hideResolved;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('Active'),
                  visualDensity: VisualDensity.compact,
                  selected: isActivePreset,
                  onSelected: (_) =>
                      _applyQuickFilter(status: null, hideResolved: true),
                ),
                ChoiceChip(
                  label: const Text('Noi'),
                  visualDensity: VisualDensity.compact,
                  selected: _selectedStatus == 'Registered',
                  onSelected: (_) => _applyQuickFilter(
                    status: 'Registered',
                    hideResolved: true,
                  ),
                ),
                ChoiceChip(
                  label: const Text('În verificare'),
                  visualDensity: VisualDensity.compact,
                  selected: _selectedStatus == 'InReview',
                  onSelected: (_) => _applyQuickFilter(
                    status: 'InReview',
                    hideResolved: true,
                  ),
                ),
                ChoiceChip(
                  label: const Text('În lucru'),
                  visualDensity: VisualDensity.compact,
                  selected: _selectedStatus == 'InProgress',
                  onSelected: (_) => _applyQuickFilter(
                    status: 'InProgress',
                    hideResolved: true,
                  ),
                ),
                ChoiceChip(
                  label: const Text('Toate'),
                  visualDensity: VisualDensity.compact,
                  selected: isAllPreset,
                  onSelected: (_) =>
                      _applyQuickFilter(status: null, hideResolved: false),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _searchController,
            builder: (_, value, _) => TextField(
              key: const Key('authority_search_field'),
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Caută după descriere sau categorie...',
                prefixIcon: const Icon(Icons.search),
                isDense: true,
                border: const OutlineInputBorder(),
                suffixIcon: value.text.isNotEmpty
                    ? IconButton(
                        tooltip: 'Șterge căutarea',
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _loadReports(targetPage: 1);
                        },
                      )
                    : null,
              ),
              onChanged: _onSearchChanged,
              onSubmitted: (_) => _loadReports(targetPage: 1),
            ),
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
                  dropdownKey: const Key('authority_category_filter'),
                  value: _selectedCategoryId,
                  hint: 'Toate categoriile',
                  icon: Icons.category_outlined,
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Toate categoriile'),
                    ),
                    ..._categories.map(
                      (c) => DropdownMenuItem<int?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                    ),
                  ],
                  onChanged: (v) {
                    setState(() => _selectedCategoryId = v);
                    _loadReports(targetPage: 1);
                  },
                ),
                FilterDropdown<String?>(
                  dropdownKey: const Key('authority_status_filter'),
                  value: _selectedStatus,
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
                  onChanged: (v) {
                    setState(() {
                      _selectedStatus = v;
                      if (v != null && !isOpenReportStatus(v)) {
                        _hideResolved = false;
                      }
                    });
                    _loadReports(targetPage: 1);
                  },
                ),
                FilterDropdown<String>(
                  dropdownKey: const Key('authority_sort_dropdown'),
                  value: _sortOrder,
                  hint: 'Sortare',
                  icon: Icons.sort_rounded,
                  items: const [
                    DropdownMenuItem(
                      value: 'heat_desc',
                      child: Text('Heat Score (descrescător)'),
                    ),
                    DropdownMenuItem(
                      value: 'heat_asc',
                      child: Text('Heat Score (crescător)'),
                    ),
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
                    if (v != null) {
                      setState(() => _sortOrder = v);
                      _loadReports(targetPage: 1);
                    }
                  },
                ),
                FilterChip(
                  key: const Key('authority_hide_resolved_chip'),
                  label: const Text('Ascunde închise'),
                  tooltip: 'Ascunde sesizările rezolvate, respinse și duplicate',
                  selected: _hideResolved,
                  onSelected: (v) {
                    setState(() {
                      _hideResolved = v;
                      if (v &&
                          _selectedStatus != null &&
                          !isOpenReportStatus(_selectedStatus!)) {
                        _selectedStatus = null;
                      }
                    });
                    _loadReports(targetPage: 1);
                  },
                ),
                if (_hasActiveFilters)
                  TextButton.icon(
                    key: const Key('authority_reset_filters_button'),
                    onPressed: _resetFilters,
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                    label: const Text('Resetează'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDataTable(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SingleChildScrollView(
            child: DataTable(
              key: const Key('authority_reports_table'),
              showCheckboxColumn: false,
              columnSpacing: 18,
              horizontalMargin: 16,
              columns: const [
                DataColumn(label: Text('Heat')),
                DataColumn(label: Text('Categorie')),
                DataColumn(label: Text('Descriere')),
                DataColumn(label: Text('Gravitate')),
                DataColumn(label: Text('Voturi')),
                DataColumn(label: Text('Stare')),
                DataColumn(label: Text('Data')),
                DataColumn(label: Text('Acțiuni')),
              ],
              rows: _reports.map((report) {
                return DataRow(
                  onSelectChanged: (_) => _openReportDetails(report),
                  cells: [
                    DataCell(
                      HeatScoreBadge(
                        heatScore: report.heatScore,
                        compact: true,
                      ),
                    ),
                    DataCell(
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(report.categoryName),
                          if (report.zoneName != null)
                            Text(
                              report.zoneName!,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                        ],
                      ),
                    ),
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Text(
                          report.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    DataCell(Text('${report.severity}/5')),
                    DataCell(
                      Text('+${report.confirmations} / -${report.denials}'),
                    ),
                    DataCell(StatusPill(status: report.status)),
                    DataCell(Text(formatReportDate(report.createdAt))),
                    DataCell(
                      FilledButton.tonalIcon(
                        key: Key('authority_open_report_${report.id}'),
                        onPressed: () => _openReportDetails(report),
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('Detalii'),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCompactCards(BuildContext context) {
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: () async {
        await Future.wait([_loadReports(), _loadCityHealth()]);
      },
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        itemCount: _reports.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (ctx, index) {
          final report = _reports[index];
          return Card(
            key: Key('authority_report_card_${report.id}'),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _openReportDetails(report),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        HeatScoreBadge(
                          heatScore: report.heatScore,
                          compact: true,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            report.categoryName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        StatusPill(status: report.status),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      report.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${report.zoneName != null ? '${report.zoneName} • ' : ''}Gravitate ${report.severity}/5 • +${report.confirmations} / -${report.denials} • ${formatReportDate(report.createdAt)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPaginationFooter(BuildContext context) {
    final theme = Theme.of(context);
    final isCompact = MediaQuery.sizeOf(context).width < 520;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              'Pagina $_page din $_totalPages',
              key: const Key('authority_pagination_label'),
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isCompact)
                IconButton.outlined(
                  key: const Key('authority_prev_page'),
                  tooltip: 'Pagina anterioară',
                  onPressed: _loadingReports || _page <= 1
                      ? null
                      : () => _loadReports(targetPage: _page - 1),
                  icon: const Icon(Icons.chevron_left_rounded),
                )
              else
                OutlinedButton.icon(
                  key: const Key('authority_prev_page'),
                  onPressed: _loadingReports || _page <= 1
                      ? null
                      : () => _loadReports(targetPage: _page - 1),
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Înapoi'),
                ),
              const SizedBox(width: 8),
              if (isCompact)
                IconButton.outlined(
                  key: const Key('authority_next_page'),
                  tooltip: 'Pagina următoare',
                  onPressed: _loadingReports || _page >= _totalPages
                      ? null
                      : () => _loadReports(targetPage: _page + 1),
                  icon: const Icon(Icons.chevron_right_rounded),
                )
              else
                OutlinedButton.icon(
                  key: const Key('authority_next_page'),
                  onPressed: _loadingReports || _page >= _totalPages
                      ? null
                      : () => _loadReports(targetPage: _page + 1),
                  icon: const Icon(Icons.chevron_right_rounded),
                  label: const Text('Următoarea'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
