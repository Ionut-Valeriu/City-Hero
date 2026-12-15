enum UserRole {
  citizen('Citizen', 'Cetățean'),
  authority('Authority', 'Autoritate'),
  admin('Admin', 'Administrator');

  final String apiValue;
  final String displayName;

  const UserRole(this.apiValue, this.displayName);

  static UserRole fromApi(String value) {
    return UserRole.values.firstWhere(
      (role) => role.apiValue.toLowerCase() == value.toLowerCase(),
      orElse: () => UserRole.citizen,
    );
  }

  String get homeRoute => switch (this) {
        UserRole.citizen => '/citizen',
        UserRole.authority => '/authority',
        UserRole.admin => '/admin/members',
      };
}

class UserSummary {
  final int id;
  final UserRole role;
  final String fullName;
  final String email;
  final String? institutionName;

  const UserSummary({
    required this.id,
    required this.role,
    required this.fullName,
    required this.email,
    this.institutionName,
  });

  factory UserSummary.fromJson(Map<String, dynamic> json) {
    return UserSummary(
      id: (json['id'] as num).toInt(),
      role: UserRole.fromApi(json['role'] as String),
      fullName: json['fullName'] as String,
      email: json['email'] as String,
      institutionName: json['institutionName'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role.apiValue,
        'fullName': fullName,
        'email': email,
        'institutionName': institutionName,
      };
}

class AuthResult {
  final bool pendingApproval;
  final String? token;
  final DateTime? expiresAt;
  final UserSummary user;

  const AuthResult({
    required this.pendingApproval,
    this.token,
    this.expiresAt,
    required this.user,
  });

  factory AuthResult.fromJson(Map<String, dynamic> json) {
    return AuthResult(
      pendingApproval: json['pendingApproval'] as bool? ?? false,
      token: json['token'] as String?,
      expiresAt: json['expiresAt'] != null
          ? DateTime.tryParse(json['expiresAt'] as String)
          : null,
      user: UserSummary.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class InstitutionMember {
  final int userId;
  final String fullName;
  final String email;
  final int institutionId;
  final String institutionName;
  final String fiscalCode;
  final DateTime createdAt;
  final DateTime? approvedAt;
  final List<int> zoneIds;
  final List<String> zoneNames;
  final List<int> categoryIds;
  final List<String> categoryNames;

  const InstitutionMember({
    required this.userId,
    required this.fullName,
    required this.email,
    required this.institutionId,
    required this.institutionName,
    required this.fiscalCode,
    required this.createdAt,
    this.approvedAt,
    this.zoneIds = const [],
    this.zoneNames = const [],
    this.categoryIds = const [],
    this.categoryNames = const [],
  });

  bool get isApproved => approvedAt != null;

  String get coverageSummary {
    final zonesPart = zoneNames.isEmpty ? 'Tot orașul' : zoneNames.join(', ');
    final catsPart =
        categoryNames.isEmpty ? 'Toate categoriile' : categoryNames.join(', ');
    return '$zonesPart • $catsPart';
  }

  factory InstitutionMember.fromJson(Map<String, dynamic> json) {
    return InstitutionMember(
      userId: (json['userId'] as num).toInt(),
      fullName: json['fullName'] as String,
      email: json['email'] as String,
      institutionId: (json['institutionId'] as num).toInt(),
      institutionName: json['institutionName'] as String,
      fiscalCode: json['fiscalCode'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      approvedAt: json['approvedAt'] != null
          ? DateTime.parse(json['approvedAt'] as String)
          : null,
      zoneIds: (json['zoneIds'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      zoneNames: (json['zoneNames'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
      categoryIds: (json['categoryIds'] as List<dynamic>? ?? const [])
          .map((e) => (e as num).toInt())
          .toList(),
      categoryNames: (json['categoryNames'] as List<dynamic>? ?? const [])
          .map((e) => e as String)
          .toList(),
    );
  }
}

class ExternalAuthorityContact {
  final int id;
  final int zoneId;
  final String zoneName;
  final int? categoryId;
  final String? categoryName;
  final String institutionName;
  final String email;

  const ExternalAuthorityContact({
    required this.id,
    required this.zoneId,
    required this.zoneName,
    this.categoryId,
    this.categoryName,
    required this.institutionName,
    required this.email,
  });

  factory ExternalAuthorityContact.fromJson(Map<String, dynamic> json) {
    return ExternalAuthorityContact(
      id: (json['id'] as num).toInt(),
      zoneId: (json['zoneId'] as num).toInt(),
      zoneName: json['zoneName'] as String? ?? '',
      categoryId: (json['categoryId'] as num?)?.toInt(),
      categoryName: json['categoryName'] as String?,
      institutionName: json['institutionName'] as String,
      email: json['email'] as String,
    );
  }
}
