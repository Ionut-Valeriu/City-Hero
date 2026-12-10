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
