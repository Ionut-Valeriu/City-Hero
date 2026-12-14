import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/widgets/role_app_scaffold.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import 'citizen_map_tab.dart';
import 'citizen_profile_tab.dart';
import 'citizen_reports_list_tab.dart';
import 'report_details_screen.dart';
import 'report_issue_screen.dart';

/// Citizen Home Shell combining E3 (Map), E4 (List), E8 (Profile), E7 (Details) and FAB '+' -> E5.
class CitizenHomeShell extends StatefulWidget {
  final bool disableNetworkTiles;

  const CitizenHomeShell({
    super.key,
    this.disableNetworkTiles = false,
  });

  @override
  State<CitizenHomeShell> createState() => _CitizenHomeShellState();
}

class _CitizenHomeShellState extends State<CitizenHomeShell> {
  final _searchController = TextEditingController();
  Timer? _searchDebounce;

  int _selectedTab = 0;
  List<CategoryItem> _categories = [];
  List<CoverageZoneItem> _zones = [];
  List<ReportItem> _reports = [];
  CitizenProfile? _profile;
  CityHealthInfo? _cityHealth;

  int? _selectedCategoryId;
  String? _selectedStatus;
  bool _hideResolved = false;
  String _sortOrder = 'newest';

  bool _loadingReports = true;
  bool _hasLoadedReportsOnce = false;
  int _reportsRequestSeq = 0;
  bool _loadingProfile = false;
  bool _loadingCityHealth = false;
  String? _reportsError;
  String? _profileError;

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
      if (mounted) _loadReports();
    });
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadCategories(),
      _loadZones(),
      _loadReports(),
      _loadProfile(),
      _loadCityHealth(),
    ]);
  }

  Future<void> _loadZones() async {
    try {
      final zones = await context.read<ReportsService>().getZones();
      if (!mounted) return;
      setState(() => _zones = zones);
    } catch (_) {
      // Optional map overlay degrades gracefully.
    }
  }

  Future<void> _loadCityHealth() async {
    setState(() => _loadingCityHealth = true);
    try {
      final health = await context.read<ReportsService>().getCityHealth();
      if (!mounted) return;
      setState(() => _cityHealth = health);
    } catch (_) {
      // CityHealth bar degrades gracefully if unavailable.
    } finally {
      if (mounted) setState(() => _loadingCityHealth = false);
    }
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await context.read<ReportsService>().getCategories();
      if (!mounted) return;
      setState(() => _categories = cats);
    } catch (_) {
      // Categories error surfaces when reports fail or user opens E5.
    }
  }

  Future<void> _loadReports() async {
    final reqId = ++_reportsRequestSeq;
    setState(() {
      _loadingReports = true;
      _reportsError = null;
    });
    try {
      final items = await context.read<ReportsService>().getReports(
            search: _searchController.text,
            categoryId: _selectedCategoryId,
            status: _selectedStatus,
            hideResolved: _hideResolved,
            sort: _sortOrder,
          );
      if (!mounted || reqId != _reportsRequestSeq) return;
      final visibleItems = _hideResolved
          ? items.where((r) => isOpenReportStatus(r.status)).toList()
          : items;
      setState(() {
        _reports = visibleItems;
        _hasLoadedReportsOnce = true;
      });
    } on ApiException catch (e) {
      if (!mounted || reqId != _reportsRequestSeq) return;
      setState(() {
        _reportsError = e.message;
        _hasLoadedReportsOnce = true;
      });
    } catch (_) {
      if (!mounted || reqId != _reportsRequestSeq) return;
      setState(() {
        _reportsError = 'Nu s-au putut încărca sesizările.';
        _hasLoadedReportsOnce = true;
      });
    } finally {
      if (mounted && reqId == _reportsRequestSeq) {
        setState(() => _loadingReports = false);
      }
    }
  }

  Future<void> _loadProfile() async {
    setState(() {
      _loadingProfile = true;
      _profileError = null;
    });
    try {
      final profile = await context.read<ReportsService>().getProfile();
      if (!mounted) return;
      setState(() => _profile = profile);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _profileError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _profileError = 'Nu s-a putut încărca profilul.');
    } finally {
      if (mounted) setState(() => _loadingProfile = false);
    }
  }

  bool get _hasActiveFilters =>
      _searchController.text.trim().isNotEmpty ||
      _selectedCategoryId != null ||
      _selectedStatus != null ||
      _hideResolved;

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _selectedCategoryId = null;
      _selectedStatus = null;
      _hideResolved = false;
      _sortOrder = 'newest';
    });
    _loadReports();
  }

  Future<void> _openReportIssueScreen() async {
    final createdOrConfirmed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReportIssueScreen(
          disableNetworkTiles: widget.disableNetworkTiles,
        ),
      ),
    );
    if (createdOrConfirmed == true && mounted) {
      await Future.wait([_loadReports(), _loadProfile(), _loadCityHealth()]);
    }
  }

  Future<void> _openReportDetails(ReportItem report) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReportDetailsScreen(
          reportId: report.id,
          disableNetworkTiles: widget.disableNetworkTiles,
        ),
      ),
    );
    if (changed == true && mounted) {
      await Future.wait([_loadReports(), _loadProfile(), _loadCityHealth()]);
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Hartă', 'Sesizări', 'Profil'];

    final activeBody = switch (_selectedTab) {
      0 => CitizenMapTab(
          reports: _reports,
          categories: _categories,
          zones: _zones,
          cityHealth: _cityHealth,
          isLoadingCityHealth: _loadingCityHealth,
          isLoading: _loadingReports,
          hasLoadedOnce: _hasLoadedReportsOnce,
          errorMessage: _reportsError,
          searchController: _searchController,
          selectedCategoryId: _selectedCategoryId,
          selectedStatus: _selectedStatus,
          hideResolved: _hideResolved,
          disableNetworkTiles: widget.disableNetworkTiles,
          onCategoryChanged: (v) {
            setState(() => _selectedCategoryId = v);
            _loadReports();
          },
          onStatusChanged: (v) {
            setState(() {
              _selectedStatus = v;
              if (v != null && !isOpenReportStatus(v)) {
                _hideResolved = false;
              }
            });
            _loadReports();
          },
          onHideResolvedChanged: (v) {
            setState(() {
              _hideResolved = v;
              if (v &&
                  _selectedStatus != null &&
                  !isOpenReportStatus(_selectedStatus!)) {
                _selectedStatus = null;
              }
            });
            _loadReports();
          },
          onSearchChanged: _onSearchChanged,
          onSearchSubmitted: _loadReports,
          onResetFilters: _hasActiveFilters ? _resetFilters : null,
          onRefresh: () {
            _loadReports();
            _loadCityHealth();
          },
          onOpenReportDetails: _openReportDetails,
        ),
      1 => CitizenReportsListTab(
          reports: _reports,
          categories: _categories,
          isLoading: _loadingReports,
          hasLoadedOnce: _hasLoadedReportsOnce,
          errorMessage: _reportsError,
          searchController: _searchController,
          selectedCategoryId: _selectedCategoryId,
          selectedStatus: _selectedStatus,
          hideResolved: _hideResolved,
          sortOrder: _sortOrder,
          onCategoryChanged: (v) {
            setState(() => _selectedCategoryId = v);
            _loadReports();
          },
          onStatusChanged: (v) {
            setState(() {
              _selectedStatus = v;
              if (v != null && !isOpenReportStatus(v)) {
                _hideResolved = false;
              }
            });
            _loadReports();
          },
          onHideResolvedChanged: (v) {
            setState(() {
              _hideResolved = v;
              if (v &&
                  _selectedStatus != null &&
                  !isOpenReportStatus(_selectedStatus!)) {
                _selectedStatus = null;
              }
            });
            _loadReports();
          },
          onSortChanged: (v) {
            setState(() => _sortOrder = v);
            _loadReports();
          },
          onSearchChanged: _onSearchChanged,
          onSearchSubmitted: _loadReports,
          onResetFilters: _hasActiveFilters ? _resetFilters : null,
          onRefresh: _loadReports,
          onOpenReportDetails: _openReportDetails,
        ),
      _ => CitizenProfileTab(
          profile: _profile,
          isLoading: _loadingProfile,
          errorMessage: _profileError,
          onRefresh: _loadProfile,
          onOpenReportDetails: _openReportDetails,
        ),
    };

    return RoleAppScaffold(
      title: 'CityHero — ${titles[_selectedTab]}',
      compactTitle: titles[_selectedTab],
      onLogoTap: () {
        if (_selectedTab != 0) {
          setState(() => _selectedTab = 0);
        }
      },
      body: activeBody,
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('citizen_add_report_fab'),
        onPressed: _openReportIssueScreen,
        icon: const Icon(Icons.add_location_alt_rounded),
        label: const Text('Raportează'),
      ),
      bottomNavigationBar: NavigationBar(
        key: const Key('citizen_bottom_nav'),
        selectedIndex: _selectedTab,
        onDestinationSelected: (index) {
          setState(() => _selectedTab = index);
          if (index == 2) {
            _loadProfile();
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Hartă',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt),
            label: 'Sesizări',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
