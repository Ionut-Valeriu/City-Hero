import 'package:cityhero_frontend/core/auth/auth_models.dart';
import 'package:cityhero_frontend/core/auth/auth_provider.dart';
import 'package:cityhero_frontend/core/auth/auth_service.dart';
import 'package:cityhero_frontend/core/network/api_client.dart';
import 'package:cityhero_frontend/core/theme/theme_provider.dart';
import 'package:cityhero_frontend/features/citizen/models/report_models.dart';
import 'package:cityhero_frontend/features/citizen/services/reports_service.dart';
import 'package:cityhero_frontend/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAccountAuthService extends AuthService {
  String? updatedFullName;
  String? changedNewPassword;

  _FakeAccountAuthService(super.apiClient);

  @override
  Future<UserSummary> updateProfile({required String fullName}) async {
    updatedFullName = fullName;
    return UserSummary(
      id: 2,
      role: UserRole.citizen,
      fullName: fullName,
      email: 'ion@test.ro',
    );
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    changedNewPassword = newPassword;
  }
}

class _StubCitizenReportsService extends ReportsService {
  _StubCitizenReportsService(super.apiClient);

  @override
  Future<List<CategoryItem>> getCategories() async => const [
        CategoryItem(id: 1, name: 'Iluminat public'),
      ];

  @override
  Future<List<ReportItem>> getReports({
    String? search,
    int? categoryId,
    String? status,
    bool hideResolved = false,
    String sort = 'newest',
  }) async =>
      const [];

  @override
  Future<CityHealthInfo> getCityHealth() async =>
      const CityHealthInfo(cityHealth: 60, tier: 'Renovation');

  @override
  Future<CitizenProfile> getProfile() async => const CitizenProfile(
        userId: 2,
        fullName: 'Ion Popescu',
        email: 'ion@test.ro',
        xp: 50,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 2,
        votesCount: 1,
        resolvedReportsCount: 1,
        myReports: [],
      );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
      'Header theme toggle, clickable user profile -> /account editing, and clickable logo -> home work seamlessly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final authService = _FakeAccountAuthService(apiClient);
    final authProvider = AuthProvider(
      apiClient: apiClient,
      authService: authService,
      initialToken: 'jwt',
      initialUser: const UserSummary(
        id: 2,
        role: UserRole.citizen,
        fullName: 'Ion Popescu',
        email: 'ion@test.ro',
      ),
      initialized: true,
    );
    final themeProvider = ThemeProvider(initialMode: ThemeMode.light);

    await tester.pumpWidget(
      CityHeroApp(
        apiClient: apiClient,
        authService: authService,
        authProvider: authProvider,
        themeProvider: themeProvider,
        reportsService: _StubCitizenReportsService(apiClient),
        disableNetworkTiles: true,
      ),
    );
    await tester.pumpAndSettle();

    // 1. Toggle Light -> Dark theme from header
    expect(themeProvider.isDark, isFalse);
    await tester.tap(find.byKey(const Key('theme_toggle_button')));
    await tester.pumpAndSettle();
    expect(themeProvider.isDark, isTrue);

    // 2. Toggle map legend on E3
    await tester.tap(find.byKey(const Key('map_legend_toggle_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map_legend_card')), findsOneWidget);

    // 3. Click user's name in header -> navigates to /account
    await tester.tap(find.byKey(const Key('app_user_account_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account_fullname_field')), findsOneWidget);

    // 4. Edit full name & save -> updates AuthProvider live
    await tester.enterText(
      find.byKey(const Key('account_fullname_field')),
      'Ion Andrei Popescu',
    );
    await tester.tap(find.byKey(const Key('account_save_profile_button')));
    await tester.pumpAndSettle();

    expect(authService.updatedFullName, equals('Ion Andrei Popescu'));
    expect(find.text('Ion Andrei Popescu'), findsAtLeastNWidgets(1));

    // 5. Click app logo -> navigates straight back to home map (E3)
    await tester.tap(find.byKey(const Key('app_logo_home_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('citizen_flutter_map')), findsOneWidget);
  });
}
