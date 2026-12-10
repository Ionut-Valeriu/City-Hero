import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/widgets/role_app_scaffold.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import 'citizen_map_tab.dart';
import 'citizen_profile_tab.dart';
import 'citizen_reports_list_tab.dart';
import 'report_issue_screen.dart';

/// Citizen Home Shell combining E3 (Map), E4 (List), E8 (Initial Profile) and FAB '+' -> E5.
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

  int _selectedTab = 0;
  List<CategoryItem> _categories = [];
  List<ReportItem> _reports = [];
  CitizenProfile? _profile;

  int? _selectedCategoryId;
  String? _selectedStatus;
  bool _hideResolved = false;
  String _sortOrder = 'newest';

  bool _loadingReports = true;
  bool _loadingProfile = false;
  String? _reportsError;
  String? _profileError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadAll());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadCategories(),
      _loadReports(),
      _loadProfile(),
    ]);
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
      if (!mounted) return;
      setState(() => _reports = items);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _reportsError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _reportsError = 'Nu s-au putut încărca sesizările.');
    } finally {
      if (mounted) setState(() => _loadingReports = false);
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

  Future<void> _openReportIssueScreen() async {
    final createdOrConfirmed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReportIssueScreen(
          disableNetworkTiles: widget.disableNetworkTiles,
        ),
      ),
    );
    if (createdOrConfirmed == true && mounted) {
      await Future.wait([_loadReports(), _loadProfile()]);
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Hartă (E3)', 'Listă sesizări (E4)', 'Profil (E8)'];

    return RoleAppScaffold(
      title: 'CityHero — ${titles[_selectedTab]}',
      body: IndexedStack(
        index: _selectedTab,
        children: [
          CitizenMapTab(
            reports: _reports,
            categories: _categories,
            isLoading: _loadingReports,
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
              setState(() => _selectedStatus = v);
              _loadReports();
            },
            onHideResolvedChanged: (v) {
              setState(() => _hideResolved = v);
              _loadReports();
            },
            onSearchSubmitted: _loadReports,
            onRefresh: _loadReports,
          ),
          CitizenReportsListTab(
            reports: _reports,
            categories: _categories,
            isLoading: _loadingReports,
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
              setState(() => _selectedStatus = v);
              _loadReports();
            },
            onHideResolvedChanged: (v) {
              setState(() => _hideResolved = v);
              _loadReports();
            },
            onSortChanged: (v) {
              setState(() => _sortOrder = v);
              _loadReports();
            },
            onSearchSubmitted: _loadReports,
            onRefresh: _loadReports,
          ),
          CitizenProfileTab(
            profile: _profile,
            isLoading: _loadingProfile,
            errorMessage: _profileError,
            onRefresh: _loadProfile,
          ),
        ],
      ),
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
