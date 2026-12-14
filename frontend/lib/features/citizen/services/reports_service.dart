import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../models/report_models.dart';

class ReportsService {
  final ApiClient _apiClient;

  ReportsService(this._apiClient);

  String resolvePhotoUrl(String photoPath) => _apiClient.resolveUrl(photoPath);

  Future<List<CategoryItem>> getCategories() async {
    final data = await _apiClient.get('/api/categories');
    final list = data as List<dynamic>;
    return list
        .map((item) => CategoryItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<CoverageZoneItem>> getZones() async {
    final data = await _apiClient.get('/api/zones');
    final list = data as List<dynamic>;
    return list
        .map((item) => CoverageZoneItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<ReportRoutingPreview> resolveRouting({
    required double latitude,
    required double longitude,
    int? categoryId,
  }) async {
    final params = <String, dynamic>{
      'lat': double.parse(latitude.toStringAsFixed(6)),
      'lon': double.parse(longitude.toStringAsFixed(6)),
    };
    if (categoryId != null) {
      params['categoryId'] = categoryId;
    }
    final data = await _apiClient.get('/api/zones/resolve', queryParameters: params);
    return ReportRoutingPreview.fromJson(data as Map<String, dynamic>);
  }

  Future<AuthorityCoverageInfo> getAuthorityCoverage() async {
    final data = await _apiClient.get('/api/authority/reports/coverage');
    return AuthorityCoverageInfo.fromJson(data as Map<String, dynamic>);
  }

  Future<List<ReportItem>> getReports({
    String? search,
    int? categoryId,
    String? status,
    bool hideResolved = false,
    String sort = 'newest',
  }) async {
    final params = <String, dynamic>{
      'hideResolved': hideResolved,
      'sort': sort,
    };
    if (search != null && search.trim().isNotEmpty) {
      params['search'] = search.trim();
    }
    if (categoryId != null) {
      params['categoryId'] = categoryId;
    }
    if (status != null && status.isNotEmpty) {
      params['status'] = status;
    }

    final data = await _apiClient.get('/api/reports', queryParameters: params);
    final list = data as List<dynamic>;
    return list
        .map((item) => ReportItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<String> uploadPhoto({
    required Uint8List bytes,
    required String fileName,
    String? contentType,
  }) async {
    final data = await _apiClient.postMultipart(
      '/api/photos',
      bytes: bytes,
      fileName: fileName,
      contentType: contentType,
    );
    final map = data as Map<String, dynamic>;
    return map['photoPath'] as String;
  }

  Future<CreateReportResult> createReport({
    required int categoryId,
    required String description,
    required int severity,
    required double latitude,
    required double longitude,
    String? photoPath,
    bool forceCreate = false,
  }) async {
    try {
      final data = await _apiClient.post(
        '/api/reports',
        data: {
          'categoryId': categoryId,
          'description': description.trim(),
          'severity': severity,
          'latitude': double.parse(latitude.toStringAsFixed(6)),
          'longitude': double.parse(longitude.toStringAsFixed(6)),
          'photoPath': photoPath,
          'forceCreate': forceCreate,
        },
      );
      return CreateReportResult.fromJson(data as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.statusCode == 409 &&
          e.code == 'NEARBY_DUPLICATE_WARNING' &&
          e.responseData != null) {
        final nearby = e.responseData!['nearbyReport'] as Map<String, dynamic>?;
        if (nearby != null) {
          throw DuplicateWarningException(
            NearbyDuplicateWarning(
              message: e.message,
              report: ReportItem.fromJson(
                nearby['report'] as Map<String, dynamic>,
              ),
              distanceMeters: (nearby['distanceMeters'] as num).toDouble(),
            ),
          );
        }
      }
      rethrow;
    }
  }

  Future<CreateReportResult> confirmReport(int reportId) async {
    return voteReport(reportId, 'Confirm');
  }

  Future<CreateReportResult> voteReport(int reportId, String type) async {
    final data = await _apiClient.post(
      '/api/reports/$reportId/votes',
      data: {'type': type},
    );
    return CreateReportResult.fromJson(data as Map<String, dynamic>);
  }

  Future<ReportDetails> getReportDetails(int reportId) async {
    final data = await _apiClient.get('/api/reports/$reportId');
    return ReportDetails.fromJson(data as Map<String, dynamic>);
  }

  Future<List<ReportHistoryItem>> getReportHistory(int reportId) async {
    final data = await _apiClient.get('/api/reports/$reportId/history');
    final list = data as List<dynamic>;
    return list
        .map((item) => ReportHistoryItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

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
    final params = <String, dynamic>{
      'hideResolved': hideResolved,
      'sort': sort,
      'page': page,
      'pageSize': pageSize,
      'scope': scope,
    };
    if (search != null && search.trim().isNotEmpty) {
      params['search'] = search.trim();
    }
    if (categoryId != null) {
      params['categoryId'] = categoryId;
    }
    if (status != null && status.isNotEmpty) {
      params['status'] = status;
    }

    final data = await _apiClient.get(
      '/api/authority/reports',
      queryParameters: params,
    );
    return PagedReports.fromJson(data as Map<String, dynamic>);
  }

  Future<UpdateReportStatusResult> updateReportStatus({
    required int reportId,
    required String newStatus,
    required String note,
  }) async {
    final data = await _apiClient.put(
      '/api/authority/reports/$reportId/status',
      data: {
        'newStatus': newStatus,
        'note': note.trim(),
      },
    );
    return UpdateReportStatusResult.fromJson(data as Map<String, dynamic>);
  }

  Future<CityHealthInfo> getCityHealth() async {
    final data = await _apiClient.get('/api/cityhealth');
    return CityHealthInfo.fromJson(data as Map<String, dynamic>);
  }

  Future<CitizenProfile> getProfile() async {
    final data = await _apiClient.get('/api/profile');
    return CitizenProfile.fromJson(data as Map<String, dynamic>);
  }
}
