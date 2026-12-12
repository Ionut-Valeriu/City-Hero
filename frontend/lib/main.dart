import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'core/auth/auth_provider.dart';
import 'core/auth/auth_service.dart';
import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'features/admin/services/admin_members_service.dart';
import 'features/citizen/services/reports_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CityHeroApp());
}

class CityHeroApp extends StatefulWidget {
  final ApiClient? apiClient;
  final AuthService? authService;
  final AuthProvider? authProvider;
  final ThemeProvider? themeProvider;
  final AdminMembersService? adminMembersService;
  final ReportsService? reportsService;
  final bool disableNetworkTiles;

  const CityHeroApp({
    super.key,
    this.apiClient,
    this.authService,
    this.authProvider,
    this.themeProvider,
    this.adminMembersService,
    this.reportsService,
    this.disableNetworkTiles = false,
  });

  @override
  State<CityHeroApp> createState() => _CityHeroAppState();
}

class _CityHeroAppState extends State<CityHeroApp> {
  late final ApiClient _apiClient;
  late final AuthService _authService;
  late final AuthProvider _authProvider;
  late final ThemeProvider _themeProvider;
  late final AdminMembersService _adminMembersService;
  late final ReportsService _reportsService;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _apiClient = widget.apiClient ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);
    _authService = widget.authService ?? AuthService(_apiClient);
    _authProvider = widget.authProvider ??
        AuthProvider(apiClient: _apiClient, authService: _authService);
    _themeProvider = widget.themeProvider ?? ThemeProvider();
    _adminMembersService =
        widget.adminMembersService ?? AdminMembersService(_apiClient);
    _reportsService = widget.reportsService ?? ReportsService(_apiClient);
    _router = createAppRouter(
      _authProvider,
      disableNetworkTiles: widget.disableNetworkTiles,
    );
    _authProvider.initialize();
    if (widget.themeProvider == null) {
      _themeProvider.initialize();
    }
  }

  @override
  void dispose() {
    _router.dispose();
    if (widget.authProvider == null) {
      _authProvider.dispose();
    }
    if (widget.themeProvider == null) {
      _themeProvider.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: _apiClient),
        Provider<AdminMembersService>.value(value: _adminMembersService),
        Provider<ReportsService>.value(value: _reportsService),
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: _themeProvider),
      ],
      child: Consumer<ThemeProvider>(
        builder: (_, themeProvider, _) => MaterialApp.router(
          title: 'CityHero',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: themeProvider.themeMode,
          themeAnimationDuration: Duration.zero,
          routerConfig: _router,
        ),
      ),
    );
  }
}
