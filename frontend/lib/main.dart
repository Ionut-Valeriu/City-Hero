import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/auth/auth_provider.dart';
import 'core/auth/auth_service.dart';
import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'features/admin/services/admin_members_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CityHeroApp());
}

class CityHeroApp extends StatefulWidget {
  final ApiClient? apiClient;
  final AuthService? authService;
  final AuthProvider? authProvider;
  final AdminMembersService? adminMembersService;

  const CityHeroApp({
    super.key,
    this.apiClient,
    this.authService,
    this.authProvider,
    this.adminMembersService,
  });

  @override
  State<CityHeroApp> createState() => _CityHeroAppState();
}

class _CityHeroAppState extends State<CityHeroApp> {
  late final ApiClient _apiClient;
  late final AuthService _authService;
  late final AuthProvider _authProvider;
  late final AdminMembersService _adminMembersService;
  late final GoRouter _router;

  @override
  void initState() {
    super.initState();
    _apiClient = widget.apiClient ?? ApiClient(baseUrl: AppConfig.apiBaseUrl);
    _authService = widget.authService ?? AuthService(_apiClient);
    _authProvider = widget.authProvider ??
        AuthProvider(apiClient: _apiClient, authService: _authService);
    _adminMembersService =
        widget.adminMembersService ?? AdminMembersService(_apiClient);
    _router = createAppRouter(_authProvider);
    _authProvider.initialize();
  }

  @override
  void dispose() {
    _router.dispose();
    if (widget.authProvider == null) {
      _authProvider.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: _apiClient),
        Provider<AdminMembersService>.value(value: _adminMembersService),
        ChangeNotifierProvider<AuthProvider>.value(value: _authProvider),
      ],
      child: MaterialApp.router(
        title: 'CityHero',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2E7D32),
            brightness: Brightness.light,
          ),
          useMaterial3: true,
        ),
        routerConfig: _router,
      ),
    );
  }
}
