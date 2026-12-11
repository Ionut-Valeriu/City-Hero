class CategoryItem {
  final int id;
  final String name;

  const CategoryItem({required this.id, required this.name});

  factory CategoryItem.fromJson(Map<String, dynamic> json) {
    return CategoryItem(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
    );
  }
}

class ReportItem {
  final int id;
  final int categoryId;
  final String categoryName;
  final String description;
  final int severity;
  final double latitude;
  final double longitude;
  final String? photoPath;
  final DateTime createdAt;
  final String status;
  final DateTime statusDate;
  final int confirmations;
  final int denials;
  final int heatScore;

  const ReportItem({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.description,
    required this.severity,
    required this.latitude,
    required this.longitude,
    this.photoPath,
    required this.createdAt,
    required this.status,
    required this.statusDate,
    required this.confirmations,
    required this.denials,
    required this.heatScore,
  });

  factory ReportItem.fromJson(Map<String, dynamic> json) {
    return ReportItem(
      id: (json['id'] as num).toInt(),
      categoryId: (json['categoryId'] as num).toInt(),
      categoryName: json['categoryName'] as String,
      description: json['description'] as String,
      severity: (json['severity'] as num).toInt(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      photoPath: json['photoPath'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      status: json['status'] as String,
      statusDate: DateTime.parse(json['statusDate'] as String),
      confirmations: (json['confirmations'] as num? ?? 0).toInt(),
      denials: (json['denials'] as num? ?? 0).toInt(),
      heatScore: (json['heatScore'] as num? ?? 0).toInt(),
    );
  }

  String get statusLabelRo => reportStatusLabelRo(status);
}

String reportStatusLabelRo(String status) => switch (status) {
      'Registered' => 'Înregistrată',
      'InReview' => 'În verificare',
      'InProgress' => 'În lucru',
      'Resolved' => 'Rezolvată',
      'Rejected' => 'Respinsă',
      'Duplicate' => 'Duplicat',
      _ => status,
    };

String severityLabelRo(int severity) => switch (severity) {
      1 => '1 — Minoră',
      2 => '2 — Scăzută',
      3 => '3 — Medie',
      4 => '4 — Ridicată',
      5 => '5 — Critică',
      _ => '$severity',
    };

List<String> allowedNextStatusesFor(String status) => switch (status) {
      'Registered' => const ['InReview'],
      'InReview' => const ['InProgress', 'Rejected', 'Duplicate'],
      'InProgress' => const ['Resolved'],
      _ => const [],
    };

bool isOpenReportStatus(String status) =>
    status == 'Registered' || status == 'InReview' || status == 'InProgress';

String reportActionLabelRo(String type) => switch (type) {
      'Create' => 'Sesizare creată',
      'StatusChange' => 'Schimbare stare',
      'Confirm' => 'Confirmare',
      'Deny' => 'Infirmare',
      _ => type,
    };

class ReportHistoryItem {
  final int id;
  final String type;
  final String? status;
  final String? note;
  final DateTime createdAt;
  final String? institutionName;

  const ReportHistoryItem({
    required this.id,
    required this.type,
    this.status,
    this.note,
    required this.createdAt,
    this.institutionName,
  });

  factory ReportHistoryItem.fromJson(Map<String, dynamic> json) {
    return ReportHistoryItem(
      id: (json['id'] as num).toInt(),
      type: json['type'] as String,
      status: json['status'] as String?,
      note: json['note'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      institutionName: json['institutionName'] as String?,
    );
  }

  String get actionLabelRo => reportActionLabelRo(type);
  String? get statusLabelRo =>
      status != null ? reportStatusLabelRo(status!) : null;
}

class ReportDetails extends ReportItem {
  final List<ReportHistoryItem> history;
  final String? latestAuthorityNote;
  final String? currentUserVote;
  final bool isOwnReport;

  const ReportDetails({
    required super.id,
    required super.categoryId,
    required super.categoryName,
    required super.description,
    required super.severity,
    required super.latitude,
    required super.longitude,
    super.photoPath,
    required super.createdAt,
    required super.status,
    required super.statusDate,
    required super.confirmations,
    required super.denials,
    required super.heatScore,
    required this.history,
    this.latestAuthorityNote,
    this.currentUserVote,
    required this.isOwnReport,
  });

  bool get isOpen => isOpenReportStatus(status);
  List<String> get allowedNextStatuses => allowedNextStatusesFor(status);

  factory ReportDetails.fromJson(Map<String, dynamic> json) {
    final rawHistory = json['history'] as List<dynamic>? ?? const [];
    return ReportDetails(
      id: (json['id'] as num).toInt(),
      categoryId: (json['categoryId'] as num).toInt(),
      categoryName: json['categoryName'] as String,
      description: json['description'] as String,
      severity: (json['severity'] as num).toInt(),
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      photoPath: json['photoPath'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      status: json['status'] as String,
      statusDate: DateTime.parse(json['statusDate'] as String),
      confirmations: (json['confirmations'] as num? ?? 0).toInt(),
      denials: (json['denials'] as num? ?? 0).toInt(),
      heatScore: (json['heatScore'] as num? ?? 0).toInt(),
      history: rawHistory
          .map((e) => ReportHistoryItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      latestAuthorityNote: json['latestAuthorityNote'] as String?,
      currentUserVote: json['currentUserVote'] as String?,
      isOwnReport: json['isOwnReport'] as bool? ?? false,
    );
  }
}

class PagedReports {
  final List<ReportItem> items;
  final int totalCount;
  final int page;
  final int pageSize;
  final int totalPages;

  const PagedReports({
    required this.items,
    required this.totalCount,
    required this.page,
    required this.pageSize,
    required this.totalPages,
  });

  factory PagedReports.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'] as List<dynamic>? ?? const [];
    return PagedReports(
      items: rawItems
          .map((e) => ReportItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      totalCount: (json['totalCount'] as num? ?? 0).toInt(),
      page: (json['page'] as num? ?? 1).toInt(),
      pageSize: (json['pageSize'] as num? ?? 20).toInt(),
      totalPages: (json['totalPages'] as num? ?? 1).toInt(),
    );
  }
}

class UpdateReportStatusResult {
  final String message;
  final ReportDetails report;

  const UpdateReportStatusResult({
    required this.message,
    required this.report,
  });

  factory UpdateReportStatusResult.fromJson(Map<String, dynamic> json) {
    return UpdateReportStatusResult(
      message: json['message'] as String,
      report: ReportDetails.fromJson(json['report'] as Map<String, dynamic>),
    );
  }
}

class CityHealthInfo {
  final int cityHealth;
  final String tier;

  const CityHealthInfo({
    required this.cityHealth,
    required this.tier,
  });

  String get tierLabelRo => switch (tier) {
        'Green' => 'Oraș verde',
        'Renovation' => 'În renovare',
        'Degraded' => 'Degradat',
        _ => tier,
      };

  factory CityHealthInfo.fromJson(Map<String, dynamic> json) {
    return CityHealthInfo(
      cityHealth: (json['cityHealth'] as num? ?? 0).toInt(),
      tier: json['tier'] as String? ?? 'Degraded',
    );
  }
}

class CreateReportResult {
  final String outcome;
  final String message;
  final ReportItem report;
  final int currentXp;
  final int currentLevel;
  final bool leveledUp;

  const CreateReportResult({
    required this.outcome,
    required this.message,
    required this.report,
    required this.currentXp,
    required this.currentLevel,
    required this.leveledUp,
  });

  factory CreateReportResult.fromJson(Map<String, dynamic> json) {
    return CreateReportResult(
      outcome: json['outcome'] as String,
      message: json['message'] as String,
      report: ReportItem.fromJson(json['report'] as Map<String, dynamic>),
      currentXp: (json['currentXp'] as num).toInt(),
      currentLevel: (json['currentLevel'] as num).toInt(),
      leveledUp: json['leveledUp'] as bool? ?? false,
    );
  }
}

class NearbyDuplicateWarning {
  final String message;
  final ReportItem report;
  final double distanceMeters;

  const NearbyDuplicateWarning({
    required this.message,
    required this.report,
    required this.distanceMeters,
  });
}

class DuplicateWarningException implements Exception {
  final NearbyDuplicateWarning warning;

  const DuplicateWarningException(this.warning);

  @override
  String toString() => warning.message;
}

class CitizenProfile {
  final int userId;
  final String fullName;
  final String email;
  final int xp;
  final int level;
  final int nextLevelXp;
  final int createdReportsCount;
  final int votesCount;
  final int resolvedReportsCount;
  final List<ReportItem> myReports;

  const CitizenProfile({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.xp,
    required this.level,
    required this.nextLevelXp,
    required this.createdReportsCount,
    required this.votesCount,
    required this.resolvedReportsCount,
    required this.myReports,
  });

  double get levelProgress {
    final currentLevelFloor = (level - 1) * 100;
    final inLevel = (xp - currentLevelFloor).clamp(0, 100);
    return inLevel / 100.0;
  }

  int get xpInCurrentLevel {
    final currentLevelFloor = (level - 1) * 100;
    return (xp - currentLevelFloor).clamp(0, 100);
  }

  factory CitizenProfile.fromJson(Map<String, dynamic> json) {
    final rawReports = json['myReports'] as List<dynamic>? ?? const [];
    return CitizenProfile(
      userId: (json['userId'] as num).toInt(),
      fullName: json['fullName'] as String,
      email: json['email'] as String,
      xp: (json['xp'] as num).toInt(),
      level: (json['level'] as num).toInt(),
      nextLevelXp: (json['nextLevelXp'] as num).toInt(),
      createdReportsCount: (json['createdReportsCount'] as num).toInt(),
      votesCount: (json['votesCount'] as num).toInt(),
      resolvedReportsCount: (json['resolvedReportsCount'] as num).toInt(),
      myReports: rawReports
          .map((e) => ReportItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
