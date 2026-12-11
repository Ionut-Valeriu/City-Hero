import 'package:cityhero_frontend/core/auth/auth_models.dart';
import 'package:cityhero_frontend/core/auth/auth_provider.dart';
import 'package:cityhero_frontend/core/auth/auth_service.dart';
import 'package:cityhero_frontend/core/network/api_client.dart';
import 'package:cityhero_frontend/features/citizen/models/report_models.dart';
import 'package:cityhero_frontend/features/citizen/services/reports_service.dart';
import 'package:cityhero_frontend/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeReportsService extends ReportsService {
  List<CategoryItem> categories;
  List<ReportItem> reports;
  CitizenProfile profile;
  bool throwDuplicateOnce;
  bool forceCreateCalled = false;
  int? confirmedReportId;
  bool lastHideResolved = false;

  _FakeReportsService(
    super.apiClient, {
    required this.categories,
    required this.reports,
    required this.profile,
    this.throwDuplicateOnce = false,
  });

  @override
  Future<List<CategoryItem>> getCategories() async => categories;

  @override
  Future<List<ReportItem>> getReports({
    String? search,
    int? categoryId,
    String? status,
    bool hideResolved = false,
    String sort = 'newest',
  }) async {
    lastHideResolved = hideResolved;
    return reports.where((r) {
      if (hideResolved && r.status == 'Resolved') return false;
      if (categoryId != null && r.categoryId != categoryId) return false;
      if (status != null && r.status != status) return false;
      if (search != null && search.trim().isNotEmpty) {
        final q = search.trim().toLowerCase();
        if (!r.description.toLowerCase().contains(q) &&
            !r.categoryName.toLowerCase().contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  @override
  Future<CityHealthInfo> getCityHealth() async =>
      const CityHealthInfo(cityHealth: 65, tier: 'Renovation');

  @override
  Future<CitizenProfile> getProfile() async => profile;

  @override
  Future<CreateReportResult> createReport({
    required int categoryId,
    required String description,
    required int severity,
    required double latitude,
    required double longitude,
    String? photoPath,
    bool forceCreate = false,
  }) async {
    if (throwDuplicateOnce && !forceCreate) {
      throwDuplicateOnce = false;
      throw DuplicateWarningException(
        NearbyDuplicateWarning(
          message:
              'Există deja o sesizare similară la 24 m distanță. Doriți să o confirmați?',
          report: reports.first,
          distanceMeters: 24.0,
        ),
      );
    }

    if (forceCreate) {
      forceCreateCalled = true;
    }

    final created = ReportItem(
      id: 99,
      categoryId: categoryId,
      categoryName: categories.first.name,
      description: description,
      severity: severity,
      latitude: latitude,
      longitude: longitude,
      createdAt: DateTime(2026, 12, 10, 12, 0),
      status: 'Registered',
      statusDate: DateTime(2026, 12, 10, 12, 0),
      confirmations: 0,
      denials: 0,
      heatScore: severity * 10,
    );
    reports = [created, ...reports];
    return CreateReportResult(
      outcome: 'Created',
      message: 'Sesizarea a fost înregistrată cu succes!',
      report: created,
      currentXp: 100,
      currentLevel: 2,
      leveledUp: true,
    );
  }

  @override
  Future<CreateReportResult> confirmReport(int reportId) async {
    confirmedReportId = reportId;
    return CreateReportResult(
      outcome: 'Confirmed',
      message: 'Sesizarea a fost confirmată cu succes!',
      report: reports.first,
      currentXp: 100,
      currentLevel: 2,
      leveledUp: true,
    );
  }
}

ReportItem _sampleReport({
  int id = 1,
  String description = 'Groapă mare pe strada principală',
  String status = 'Registered',
  String? photoPath,
}) {
  return ReportItem(
    id: id,
    categoryId: 1,
    categoryName: 'Străzi / Alei / Trotuare / Poduri',
    description: description,
    severity: 4,
    latitude: 44.4268,
    longitude: 26.1025,
    photoPath: photoPath,
    createdAt: DateTime(2026, 12, 10, 10, 0),
    status: status,
    statusDate: DateTime(2026, 12, 10, 10, 0),
    confirmations: 2,
    denials: 0,
    heatScore: 50,
  );
}

CityHeroApp _buildCitizenApp(_FakeReportsService reportsService) {
  final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
  final authService = AuthService(apiClient);
  final authProvider = AuthProvider(
    apiClient: apiClient,
    authService: authService,
    initialToken: 'citizen-jwt',
    initialUser: const UserSummary(
      id: 2,
      role: UserRole.citizen,
      fullName: 'Ion Cetățean',
      email: 'ion@test.ro',
    ),
    initialized: true,
  );

  return CityHeroApp(
    apiClient: apiClient,
    authService: authService,
    authProvider: authProvider,
    reportsService: reportsService,
    disableNetworkTiles: true,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('E3 Map and E4 List render reports and filter out resolved items',
      (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final fakeReports = _FakeReportsService(
      apiClient,
      categories: const [
        CategoryItem(id: 1, name: 'Străzi / Alei / Trotuare / Poduri'),
      ],
      reports: [
        _sampleReport(id: 1, description: 'Groapă deschisă pe bulevard', status: 'Registered'),
        _sampleReport(id: 2, description: 'Bec reparat în parc', status: 'Resolved'),
      ],
      profile: CitizenProfile(
        userId: 2,
        fullName: 'Ion Cetățean',
        email: 'ion@test.ro',
        xp: 30,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 1,
        votesCount: 0,
        resolvedReportsCount: 0,
        myReports: [_sampleReport(id: 1)],
      ),
    );

    await tester.pumpWidget(_buildCitizenApp(fakeReports));
    await tester.pumpAndSettle();

    // E3 Map renders both pins and zoom controls initially
    expect(find.byKey(const Key('citizen_flutter_map')), findsOneWidget);
    expect(find.byKey(const Key('map_zoom_in_button')), findsOneWidget);
    expect(find.byKey(const Key('map_zoom_out_button')), findsOneWidget);
    expect(find.byKey(const Key('map_pin_1')), findsOneWidget);
    expect(find.byKey(const Key('map_pin_2')), findsOneWidget);

    // Toggle "Ascunde rezolvate" -> hides pin 2
    await tester.ensureVisible(find.byKey(const Key('hide_resolved_chip')));
    await tester.tap(find.byKey(const Key('hide_resolved_chip')));
    await tester.pumpAndSettle();
    expect(fakeReports.lastHideResolved, isTrue);
    expect(find.byKey(const Key('map_pin_1')), findsOneWidget);
    expect(find.byKey(const Key('map_pin_2')), findsNothing);

    // Switch to E4 List tab
    await tester.tap(find.text('Sesizări'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('report_list_card_1')), findsOneWidget);
    expect(find.text('Groapă deschisă pe bulevard'), findsOneWidget);

    // Tap report card -> preview sheet opens with explicit close button
    await tester.tap(find.byKey(const Key('report_list_card_1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview_close_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('preview_close_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('preview_close_button')), findsNothing);
  });

  testWidgets('Mobile 400x834 layout renders AppBar cleanly without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(400, 834);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final fakeReports = _FakeReportsService(
      apiClient,
      categories: const [CategoryItem(id: 1, name: 'Iluminat public')],
      reports: [_sampleReport(id: 1)],
      profile: const CitizenProfile(
        userId: 2,
        fullName: 'Ion Cetățean',
        email: 'ion@test.ro',
        xp: 10,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 1,
        votesCount: 0,
        resolvedReportsCount: 0,
        myReports: [],
      ),
    );

    await tester.pumpWidget(_buildCitizenApp(fakeReports));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('global_logout_button')), findsOneWidget);
  });

  testWidgets('E5 validates description, shows E6 duplicate modal, and handles Confirmă + Level-up alert',
      (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final fakeReports = _FakeReportsService(
      apiClient,
      categories: const [
        CategoryItem(id: 1, name: 'Străzi / Alei / Trotuare / Poduri'),
      ],
      reports: [
        _sampleReport(
          id: 7,
          description: 'Groapă existentă la 24m',
          photoPath: '/api/photos/0123456789abcdef0123456789abcdef.jpg',
        ),
      ],
      profile: const CitizenProfile(
        userId: 2,
        fullName: 'Ion Cetățean',
        email: 'ion@test.ro',
        xp: 98,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 9,
        votesCount: 4,
        resolvedReportsCount: 0,
        myReports: [],
      ),
      throwDuplicateOnce: true,
    );

    await tester.pumpWidget(_buildCitizenApp(fakeReports));
    await tester.pumpAndSettle();

    // Open E5 via FAB
    await tester.tap(find.byKey(const Key('citizen_add_report_fab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('e5_zoom_in_button')), findsOneWidget);
    expect(find.byKey(const Key('e5_zoom_out_button')), findsOneWidget);

    // Validation check: short description (<10 chars)
    await tester.enterText(find.byKey(const Key('report_description_field')), 'scurt');
    await tester.ensureVisible(find.byKey(const Key('report_submit_button')));
    await tester.tap(find.byKey(const Key('report_submit_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('cel puțin 10 caractere'), findsOneWidget);

    // Valid description -> triggers E6 Duplicate Warning modal
    await tester.enterText(
      find.byKey(const Key('report_description_field')),
      'Groapă periculoasă observată astăzi pe stradă',
    );
    await tester.ensureVisible(find.byKey(const Key('report_submit_button')));
    await tester.tap(find.byKey(const Key('report_submit_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('duplicate_warning_dialog')), findsOneWidget);
    expect(find.text('Groapă existentă la 24m'), findsOneWidget);

    // Click "Confirmă" on E6 -> calls confirmReport(7) and shows Level-up dialog
    await tester.tap(find.byKey(const Key('e6_confirm_existing_button')));
    await tester.pumpAndSettle();

    expect(fakeReports.confirmedReportId, equals(7));
    expect(find.byKey(const Key('level_up_dialog')), findsOneWidget);
    expect(find.text('Ai atins nivelul 2!'), findsOneWidget);
  });

  testWidgets('E8 Profile displays Level badge, XP bar, and My Reports list',
      (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final fakeReports = _FakeReportsService(
      apiClient,
      categories: const [
        CategoryItem(id: 1, name: 'Străzi / Alei / Trotuare / Poduri'),
      ],
      reports: const [],
      profile: CitizenProfile(
        userId: 2,
        fullName: 'Ion Cetățean',
        email: 'ion@test.ro',
        xp: 140,
        level: 2,
        nextLevelXp: 200,
        createdReportsCount: 4,
        votesCount: 5,
        resolvedReportsCount: 1,
        myReports: [
          _sampleReport(id: 15, description: 'Trotuar deteriorat lângă școală'),
        ],
      ),
    );

    await tester.pumpWidget(_buildCitizenApp(fakeReports));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_level_badge')), findsOneWidget);
    expect(find.text('Nivel 2'), findsOneWidget);
    expect(find.text('140 XP total'), findsOneWidget);
    expect(find.byKey(const Key('profile_xp_bar')), findsOneWidget);
    expect(find.byKey(const Key('my_report_card_15')), findsOneWidget);
    expect(find.textContaining('Trotuar deteriorat'), findsOneWidget);
  });
}
