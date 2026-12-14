import 'package:cityhero_frontend/core/auth/auth_models.dart';
import 'package:cityhero_frontend/core/auth/auth_provider.dart';
import 'package:cityhero_frontend/core/auth/auth_service.dart';
import 'package:cityhero_frontend/core/network/api_client.dart';
import 'package:cityhero_frontend/features/admin/services/admin_members_service.dart';
import 'package:cityhero_frontend/features/citizen/models/report_models.dart';
import 'package:cityhero_frontend/features/citizen/services/reports_service.dart';
import 'package:cityhero_frontend/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService extends AuthService {
  Future<AuthResult> Function(String email, String password)? onLogin;
  Future<AuthResult> Function({
    required String accountType,
    required String fullName,
    required String email,
    required String password,
    String? institutionName,
    String? fiscalCode,
  })? onRegister;

  _FakeAuthService(super.apiClient);

  @override
  Future<AuthResult> login({
    required String email,
    required String password,
  }) {
    return onLogin!(email, password);
  }

  @override
  Future<AuthResult> register({
    required String accountType,
    required String fullName,
    required String email,
    required String password,
    String? institutionName,
    String? fiscalCode,
    List<int>? requestedZoneIds,
    List<int>? requestedCategoryIds,
  }) {
    return onRegister!(
      accountType: accountType,
      fullName: fullName,
      email: email,
      password: password,
      institutionName: institutionName,
      fiscalCode: fiscalCode,
    );
  }
}

class _FakeAdminMembersService extends AdminMembersService {
  List<InstitutionMember> members;
  final List<int> approvedIds = [];
  final List<int> rejectedIds = [];

  _FakeAdminMembersService(super.apiClient, this.members);

  @override
  Future<List<InstitutionMember>> getMembers({String status = 'all'}) async {
    if (status == 'pending') {
      return members.where((m) => !m.isApproved).toList();
    }
    if (status == 'approved') {
      return members.where((m) => m.isApproved).toList();
    }
    return members;
  }

  @override
  Future<InstitutionMember> approveMember(
    int userId, {
    List<int>? zoneIds,
    List<int>? categoryIds,
  }) async {
    approvedIds.add(userId);
    final idx = members.indexWhere((m) => m.userId == userId);
    final existing = members[idx];
    final updated = InstitutionMember(
      userId: existing.userId,
      fullName: existing.fullName,
      email: existing.email,
      institutionId: existing.institutionId,
      institutionName: existing.institutionName,
      fiscalCode: existing.fiscalCode,
      createdAt: existing.createdAt,
      approvedAt: DateTime.now().toUtc(),
    );
    members[idx] = updated;
    return updated;
  }

  @override
  Future<void> rejectMember(int userId) async {
    rejectedIds.add(userId);
    members.removeWhere((m) => m.userId == userId);
  }
}

class _StubReportsService extends ReportsService {
  _StubReportsService(super.apiClient);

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
      const CityHealthInfo(cityHealth: 50, tier: 'Renovation');

  @override
  Future<CitizenProfile> getProfile() async => const CitizenProfile(
        userId: 2,
        fullName: 'Ion Popescu',
        email: 'ion@test.ro',
        xp: 0,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 0,
        votesCount: 0,
        resolvedReportsCount: 0,
        myReports: [],
      );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('E1 shows pending institutional approval error on 403', (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final authService = _FakeAuthService(apiClient)
      ..onLogin = (email, password) async {
        throw const ApiException(
          statusCode: 403,
          code: 'INSTITUTION_NOT_APPROVED',
          message: 'Contul instituțional nu a fost încă aprobat de către Administrator.',
        );
      };
    final authProvider = AuthProvider(
      apiClient: apiClient,
      authService: authService,
      initialized: true,
    );

    await tester.pumpWidget(
      CityHeroApp(
        apiClient: apiClient,
        authService: authService,
        authProvider: authProvider,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('login_email_field')), 'auth@primaria.ro');
    await tester.enterText(find.byKey(const Key('login_password_field')), 'Password123!');
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_error_banner')), findsOneWidget);
    expect(find.textContaining('nu a fost încă aprobat'), findsOneWidget);
  });

  testWidgets('E2 toggles Authority fields, validates CIF, and routes back to E1 on pending signup', (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final authService = _FakeAuthService(apiClient)
      ..onRegister = ({
        required accountType,
        required fullName,
        required email,
        required password,
        institutionName,
        fiscalCode,
      }) async {
        return AuthResult(
          pendingApproval: true,
          user: UserSummary(
            id: 5,
            role: UserRole.authority,
            fullName: fullName,
            email: email,
            institutionName: institutionName,
          ),
        );
      };
    final authProvider = AuthProvider(
      apiClient: apiClient,
      authService: authService,
      initialized: true,
    );

    await tester.pumpWidget(
      CityHeroApp(
        apiClient: apiClient,
        authService: authService,
        authProvider: authProvider,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('go_to_register_button')));
    await tester.pumpAndSettle();

    // Initially Citizen: CIF field not shown
    expect(find.byKey(const Key('register_cif_field')), findsNothing);

    // Switch to Authority
    await tester.tap(find.text('Autoritate'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('register_cif_field')), findsOneWidget);

    // Fill invalid non-numeric CIF first
    await tester.enterText(find.byKey(const Key('register_fullname_field')), 'Maria Ionescu');
    await tester.enterText(find.byKey(const Key('register_email_field')), 'maria@primaria.ro');
    await tester.enterText(find.byKey(const Key('register_password_field')), 'Password123!');
    await tester.enterText(find.byKey(const Key('register_institution_name_field')), 'Primaria S1');
    await tester.enterText(find.byKey(const Key('register_cif_field')), '12AB34');
    await tester.ensureVisible(find.byKey(const Key('register_submit_button')));
    await tester.tap(find.byKey(const Key('register_submit_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('CIF-ul trebuie să conțină doar cifre'), findsOneWidget);

    // Fix CIF and submit -> returns to E1 with approval notice
    await tester.enterText(find.byKey(const Key('register_cif_field')), '4505359');
    await tester.ensureVisible(find.byKey(const Key('register_submit_button')));
    await tester.tap(find.byKey(const Key('register_submit_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
    expect(find.textContaining('așteaptă aprobarea Administratorului'), findsOneWidget);
  });

  testWidgets('Citizen login routes to E3 shell and global Logout returns to E1', (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final authService = _FakeAuthService(apiClient)
      ..onLogin = (email, password) async {
        return const AuthResult(
          pendingApproval: false,
          token: 'fake-jwt-token',
          user: UserSummary(
            id: 2,
            role: UserRole.citizen,
            fullName: 'Ion Popescu',
            email: 'ion@test.ro',
          ),
        );
      };
    final authProvider = AuthProvider(
      apiClient: apiClient,
      authService: authService,
      initialized: true,
    );

    await tester.pumpWidget(
      CityHeroApp(
        apiClient: apiClient,
        authService: authService,
        authProvider: authProvider,
        reportsService: _StubReportsService(apiClient),
        disableNetworkTiles: true,
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('login_email_field')), 'ion@test.ro');
    await tester.enterText(find.byKey(const Key('login_password_field')), 'Password123!');
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('citizen_flutter_map')), findsOneWidget);
    expect(find.byKey(const Key('global_logout_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('global_logout_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_submit_button')), findsOneWidget);
  });

  testWidgets('Admin sees E12 pending institution table and can approve a request', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final authService = _FakeAuthService(apiClient);
    final authProvider = AuthProvider(
      apiClient: apiClient,
      authService: authService,
      initialToken: 'admin-jwt',
      initialUser: const UserSummary(
        id: 1,
        role: UserRole.admin,
        fullName: 'Administrator',
        email: 'admin@cityhero.ro',
      ),
      initialized: true,
    );
    final adminService = _FakeAdminMembersService(apiClient, [
      InstitutionMember(
        userId: 7,
        fullName: 'Elena Popa',
        email: 'elena@primaria.ro',
        institutionId: 1,
        institutionName: 'Primăria Municipiului',
        fiscalCode: '4267117',
        createdAt: DateTime(2026, 12, 2, 10, 0),
        approvedAt: null,
      ),
    ]);

    await tester.pumpWidget(
      CityHeroApp(
        apiClient: apiClient,
        authService: authService,
        authProvider: authProvider,
        adminMembersService: adminService,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Conturi instituții (E12)'), findsOneWidget);
    expect(find.text('Elena Popa'), findsOneWidget);
    expect(find.text('4267117'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('approve_member_7')));
    await tester.tap(find.byKey(const Key('approve_member_7')));
    await tester.pumpAndSettle();

    expect(adminService.approvedIds, contains(7));
    expect(find.text('Elena Popa'), findsNothing); // removed from pending filter
  });
}
