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

class _FakeSprint3ReportsService extends ReportsService {
  List<CategoryItem> categories;
  List<ReportItem> reports;
  Map<int, ReportDetails> detailsById;
  CityHealthInfo cityHealth;
  CitizenProfile profile;

  String? lastVoteType;
  int? lastVotedReportId;
  String? lastUpdatedStatus;
  String? lastUpdatedNote;
  int? lastAuthorityPage;

  _FakeSprint3ReportsService(
    super.apiClient, {
    required this.categories,
    required this.reports,
    required this.detailsById,
    required this.cityHealth,
    required this.profile,
  });

  @override
  Future<List<CategoryItem>> getCategories() async => categories;

  @override
  Future<CityHealthInfo> getCityHealth() async => cityHealth;

  @override
  Future<CitizenProfile> getProfile() async => profile;

  @override
  Future<List<ReportItem>> getReports({
    String? search,
    int? categoryId,
    String? status,
    bool hideResolved = false,
    String sort = 'newest',
  }) async {
    return reports.where((r) {
      if (hideResolved && r.status == 'Resolved') return false;
      if (categoryId != null && r.categoryId != categoryId) return false;
      if (status != null && r.status != status) return false;
      return true;
    }).toList();
  }

  @override
  Future<ReportDetails> getReportDetails(int reportId) async {
    return detailsById[reportId]!;
  }

  @override
  Future<CreateReportResult> voteReport(int reportId, String type) async {
    lastVotedReportId = reportId;
    lastVoteType = type;

    final existing = detailsById[reportId]!;
    final nextConfirmations =
        existing.confirmations + (type == 'Confirm' ? 1 : 0);
    final nextDenials = existing.denials + (type == 'Deny' ? 1 : 0);
    final nextHeat = existing.heatScore + (type == 'Confirm' ? 5 : -5);

    final updated = ReportDetails(
      id: existing.id,
      categoryId: existing.categoryId,
      categoryName: existing.categoryName,
      description: existing.description,
      severity: existing.severity,
      latitude: existing.latitude,
      longitude: existing.longitude,
      photoPath: existing.photoPath,
      createdAt: existing.createdAt,
      status: existing.status,
      statusDate: existing.statusDate,
      confirmations: nextConfirmations,
      denials: nextDenials,
      heatScore: nextHeat,
      history: existing.history,
      latestAuthorityNote: existing.latestAuthorityNote,
      currentUserVote: type,
      isOwnReport: existing.isOwnReport,
    );
    detailsById[reportId] = updated;

    return CreateReportResult(
      outcome: type == 'Confirm' ? 'Confirmed' : 'Denied',
      message: type == 'Confirm'
          ? 'Sesizarea a fost confirmată cu succes! (+2 XP)'
          : 'Sesizarea a fost infirmată.',
      report: updated,
      currentXp: 100,
      currentLevel: 2,
      leveledUp: type == 'Confirm',
    );
  }

  @override
  Future<PagedReports> getAuthorityReports({
    String? search,
    int? categoryId,
    String? status,
    bool hideResolved = false,
    String sort = 'heat_desc',
    int page = 1,
    int pageSize = 20,
    String scope = 'assigned',
  }) async {
    lastAuthorityPage = page;
    final filtered = reports.where((r) {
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

    if (sort == 'heat_desc') {
      filtered.sort((a, b) => b.heatScore.compareTo(a.heatScore));
    } else if (sort == 'heat_asc') {
      filtered.sort((a, b) => a.heatScore.compareTo(b.heatScore));
    }

    return PagedReports(
      items: filtered,
      totalCount: filtered.length,
      page: page,
      pageSize: pageSize,
      totalPages: 1,
    );
  }

  @override
  Future<UpdateReportStatusResult> updateReportStatus({
    required int reportId,
    required String newStatus,
    required String note,
  }) async {
    lastUpdatedStatus = newStatus;
    lastUpdatedNote = note;

    final existing = detailsById[reportId]!;
    final newEntry = ReportHistoryItem(
      id: existing.history.length + 100,
      type: 'StatusChange',
      status: newStatus,
      note: note,
      createdAt: DateTime(2026, 12, 12, 11, 30),
      institutionName: 'Primăria Sector 1',
    );
    final updated = ReportDetails(
      id: existing.id,
      categoryId: existing.categoryId,
      categoryName: existing.categoryName,
      description: existing.description,
      severity: existing.severity,
      latitude: existing.latitude,
      longitude: existing.longitude,
      photoPath: existing.photoPath,
      createdAt: existing.createdAt,
      status: newStatus,
      statusDate: newEntry.createdAt,
      confirmations: existing.confirmations,
      denials: existing.denials,
      heatScore: existing.heatScore,
      history: [...existing.history, newEntry],
      latestAuthorityNote: note,
      currentUserVote: existing.currentUserVote,
      isOwnReport: existing.isOwnReport,
    );
    detailsById[reportId] = updated;
    reports = [
      for (final r in reports) r.id == reportId ? updated : r,
    ];

    return UpdateReportStatusResult(
      message: 'Starea sesizării a fost actualizată cu succes.',
      report: updated,
    );
  }
}

ReportDetails _sampleDetails({
  required int id,
  required String description,
  String status = 'Registered',
  int heatScore = 60,
  int confirmations = 2,
  int denials = 0,
  bool isOwnReport = false,
  String? currentUserVote,
  String? latestAuthorityNote,
  List<ReportHistoryItem>? history,
}) {
  return ReportDetails(
    id: id,
    categoryId: 1,
    categoryName: 'Iluminat public',
    description: description,
    severity: 4,
    latitude: 44.4268,
    longitude: 26.1025,
    createdAt: DateTime(2026, 12, 11, 10, 0),
    status: status,
    statusDate: DateTime(2026, 12, 11, 12, 0),
    confirmations: confirmations,
    denials: denials,
    heatScore: heatScore,
    isOwnReport: isOwnReport,
    currentUserVote: currentUserVote,
    latestAuthorityNote: latestAuthorityNote,
    history: history ??
        [
          ReportHistoryItem(
            id: 1,
            type: 'Create',
            status: 'Registered',
            createdAt: DateTime(2026, 12, 11, 10, 0),
          ),
        ],
  );
}

CityHeroApp _buildApp({
  required UserSummary user,
  required _FakeSprint3ReportsService reportsService,
}) {
  final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
  final authService = AuthService(apiClient);
  final authProvider = AuthProvider(
    apiClient: apiClient,
    authService: authService,
    initialToken: 'test-jwt',
    initialUser: user,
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

  testWidgets(
      'E3 shows CityHealth bar and E7 allows Confirm vote (+Level-up) while blocking self-vote',
      (tester) async {
    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final otherReport = _sampleDetails(
      id: 10,
      description: 'Stâlp de iluminat defect la intersecție',
      status: 'InReview',
      heatScore: 65,
      latestAuthorityNote: 'Echipa verifică instalația electrică.',
      history: [
        ReportHistoryItem(
          id: 1,
          type: 'Create',
          status: 'Registered',
          createdAt: DateTime(2026, 12, 11, 10, 0),
        ),
        ReportHistoryItem(
          id: 2,
          type: 'StatusChange',
          status: 'InReview',
          note: 'Echipa verifică instalația electrică.',
          institutionName: 'Primăria Sector 1',
          createdAt: DateTime(2026, 12, 11, 12, 0),
        ),
      ],
    );
    final ownReport = _sampleDetails(
      id: 11,
      description: 'Bec ars pe aleea din parc',
      isOwnReport: true,
    );

    final service = _FakeSprint3ReportsService(
      apiClient,
      categories: const [CategoryItem(id: 1, name: 'Iluminat public')],
      reports: [otherReport, ownReport],
      detailsById: {10: otherReport, 11: ownReport},
      cityHealth: const CityHealthInfo(cityHealth: 75, tier: 'Green'),
      profile: CitizenProfile(
        userId: 2,
        fullName: 'Ion Cetățean',
        email: 'ion@test.ro',
        xp: 98,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 1,
        votesCount: 0,
        resolvedReportsCount: 0,
        myReports: [ownReport],
      ),
    );

    await tester.pumpWidget(
      _buildApp(
        user: const UserSummary(
          id: 2,
          role: UserRole.citizen,
          fullName: 'Ion Cetățean',
          email: 'ion@test.ro',
        ),
        reportsService: service,
      ),
    );
    await tester.pumpAndSettle();

    // E3 shows City Health % bar (#53)
    expect(find.byKey(const Key('city_health_bar')), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('Oraș verde'), findsOneWidget);

    // Go to E4 List and open E7 directly via Detalii button on report #10
    await tester.tap(find.text('Sesizări'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report_details_btn_10')));
    await tester.pumpAndSettle();

    // E7 renders authority note, voting buttons, and history (scroll ListView to inspect lower sections)
    final listScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.byKey(const Key('e7_authority_note_card')),
      250,
      scrollable: listScrollable,
    );
    expect(find.byKey(const Key('e7_authority_note_card')), findsOneWidget);
    expect(
      find.text('Echipa verifică instalația electrică.'),
      findsAtLeastNWidgets(1),
    );

    await tester.scrollUntilVisible(
      find.byKey(const Key('vote_confirm_button')),
      250,
      scrollable: listScrollable,
    );
    expect(find.byKey(const Key('vote_confirm_button')), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('e7_history_section')),
      250,
      scrollable: listScrollable,
    );
    expect(find.byKey(const Key('e7_history_section')), findsOneWidget);

    // Vote Confirm -> triggers Level-up dialog & updates to already-voted state
    await tester.scrollUntilVisible(
      find.byKey(const Key('vote_confirm_button')),
      -250,
      scrollable: listScrollable,
    );
    await tester.tap(find.byKey(const Key('vote_confirm_button')));
    await tester.pumpAndSettle();

    expect(service.lastVotedReportId, equals(10));
    expect(service.lastVoteType, equals('Confirm'));
    expect(find.byKey(const Key('level_up_dialog')), findsOneWidget);

    await tester.tap(find.text('Continuă'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('e7_already_voted_notice')), findsOneWidget);
    expect(find.byKey(const Key('vote_confirm_button')), findsNothing);

    // Back to E4 and open own report #11 via preview sheet -> "Vezi detalii, istoric și votează"
    await tester.tap(find.byKey(const Key('e7_back_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('report_list_card_11')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('open_report_details_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open_report_details_button')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('e7_own_report_notice')),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('e7_own_report_notice')), findsOneWidget);
    expect(find.byKey(const Key('vote_confirm_button')), findsNothing);
  });

  testWidgets(
      'E9 Authority Dashboard displays CityHealth, Heat queue, E10 details, and E11 mandatory note validation',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final urgentReport = _sampleDetails(
      id: 21,
      description: 'Semafor nefuncțional la Piața Victoriei',
      status: 'Registered',
      heatScore: 85,
    );
    final lowerReport = _sampleDetails(
      id: 22,
      description: 'Bancă deteriorată în parc',
      status: 'InReview',
      heatScore: 30,
    );

    final service = _FakeSprint3ReportsService(
      apiClient,
      categories: const [CategoryItem(id: 1, name: 'Iluminat public')],
      reports: [lowerReport, urgentReport],
      detailsById: {21: urgentReport, 22: lowerReport},
      cityHealth: const CityHealthInfo(cityHealth: 48, tier: 'Renovation'),
      profile: const CitizenProfile(
        userId: 3,
        fullName: 'Reprezentant Primărie',
        email: 'auth@primaria.ro',
        xp: 0,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 0,
        votesCount: 0,
        resolvedReportsCount: 0,
        myReports: [],
      ),
    );

    await tester.pumpWidget(
      _buildApp(
        user: const UserSummary(
          id: 3,
          role: UserRole.authority,
          fullName: 'Reprezentant Primărie',
          email: 'auth@primaria.ro',
          institutionName: 'Primăria Sector 1',
        ),
        reportsService: service,
      ),
    );
    await tester.pumpAndSettle();

    // E9 renders institution header, CityHealth bar, and prioritized DataTable
    expect(find.text('Primăria Sector 1'), findsOneWidget);
    expect(find.byKey(const Key('city_health_bar')), findsOneWidget);
    expect(find.text('48%'), findsOneWidget);
    expect(find.byKey(const Key('authority_reports_table')), findsOneWidget);
    expect(find.text('Semafor nefuncțional la Piața Victoriei'), findsOneWidget);

    // Open E10 Authority Report Details for report #21
    await tester.ensureVisible(
      find.byKey(const Key('authority_open_report_21')),
    );
    await tester.tap(find.byKey(const Key('authority_open_report_21')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('e10_status_actions_card')), findsOneWidget);
    expect(find.byKey(const Key('open_status_modal_button')), findsOneWidget);

    // Open E11 modal on Registered -> single transition (no dropdown), submitting blank note shows validation error
    await tester.tap(find.byKey(const Key('open_status_modal_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('update_status_dialog')), findsOneWidget);
    expect(
      find.byKey(const Key('status_single_transition_display')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('status_transition_dropdown')), findsNothing);

    await tester.tap(find.byKey(const Key('status_submit_button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Nota explicativă pentru cetățeni este obligatorie.'),
      findsOneWidget,
    );

    // Fill valid note and submit Registered -> InReview
    await tester.enterText(
      find.byKey(const Key('status_note_field')),
      'Echipa tehnică a fost alocată pentru verificare în teren.',
    );
    await tester.tap(find.byKey(const Key('status_submit_button')));
    await tester.pumpAndSettle();

    expect(service.lastUpdatedStatus, equals('InReview'));
    expect(
      service.lastUpdatedNote,
      equals('Echipa tehnică a fost alocată pentru verificare în teren.'),
    );
    expect(find.byKey(const Key('update_status_dialog')), findsNothing);
    expect(
      find.text('Echipa tehnică a fost alocată pentru verificare în teren.'),
      findsOneWidget,
    );

    // Open E11 modal again on InReview -> multiple choices show compact dropdown
    await tester.tap(find.byKey(const Key('open_status_modal_button')));
    await tester.pumpAndSettle();
    final dropdownTrigger = find.byKey(const Key('status_transition_dropdown'));
    expect(dropdownTrigger, findsOneWidget);
    expect(
      find.byKey(const Key('status_single_transition_display')),
      findsNothing,
    );

    // Open dropdown menu -> verify width matches trigger (210px) and height hugs the 3 items (no 300px empty tail)
    await tester.tap(dropdownTrigger);
    await tester.pumpAndSettle();
    final triggerSize = tester.getSize(dropdownTrigger);
    final firstMenuItem = find.byType(MenuItemButton).first;
    final menuMaterial = find.ancestor(
      of: firstMenuItem,
      matching: find.byType(Material),
    ).first;
    final menuSize = tester.getSize(menuMaterial);
    expect(menuSize.width, closeTo(triggerSize.width, 1.0));
    expect(menuSize.height, lessThan(200.0));

    // Close menu and modal
    await tester.tap(find.text('Respinsă'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('status_cancel_button')));
    await tester.pumpAndSettle();
  });

  testWidgets('E9 Authority Dashboard renders compact cards cleanly on mobile 400x834',
      (tester) async {
    tester.view.physicalSize = const Size(400, 834);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final apiClient = ApiClient(baseUrl: 'http://localhost:8080');
    final r = _sampleDetails(
      id: 30,
      description: 'Groapă pe bulevard',
      heatScore: 70,
    );
    final service = _FakeSprint3ReportsService(
      apiClient,
      categories: const [CategoryItem(id: 1, name: 'Iluminat public')],
      reports: [r],
      detailsById: {30: r},
      cityHealth: const CityHealthInfo(cityHealth: 25, tier: 'Degraded'),
      profile: const CitizenProfile(
        userId: 3,
        fullName: 'Autoritate Mobil',
        email: 'auth@primaria.ro',
        xp: 0,
        level: 1,
        nextLevelXp: 100,
        createdReportsCount: 0,
        votesCount: 0,
        resolvedReportsCount: 0,
        myReports: [],
      ),
    );

    await tester.pumpWidget(
      _buildApp(
        user: const UserSummary(
          id: 3,
          role: UserRole.authority,
          fullName: 'Autoritate Mobil',
          email: 'auth@primaria.ro',
          institutionName: 'Primăria Sector 1',
        ),
        reportsService: service,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('city_health_bar')), findsOneWidget);
    expect(find.byKey(const Key('authority_report_card_30')), findsOneWidget);
  });
}
