import '../../../core/auth/auth_models.dart';
import '../../../core/network/api_client.dart';

class AdminMembersService {
  final ApiClient _apiClient;

  AdminMembersService(this._apiClient);

  Future<List<InstitutionMember>> getMembers({String status = 'all'}) async {
    final data = await _apiClient.get(
      '/api/admin/members',
      queryParameters: {'status': status},
    );
    final list = data as List<dynamic>;
    return list
        .map((item) => InstitutionMember.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<InstitutionMember> approveMember(
    int userId, {
    List<int>? zoneIds,
    List<int>? categoryIds,
  }) async {
    final payload = <String, dynamic>{'approved': true};
    if (zoneIds != null) payload['zoneIds'] = zoneIds;
    if (categoryIds != null) payload['categoryIds'] = categoryIds;

    final data = await _apiClient.put(
      '/api/admin/members/$userId',
      data: payload,
    );
    return InstitutionMember.fromJson(data as Map<String, dynamic>);
  }

  Future<InstitutionMember> updateMemberCoverage(
    int userId, {
    required List<int> zoneIds,
    required List<int> categoryIds,
  }) async {
    final data = await _apiClient.put(
      '/api/admin/members/$userId/coverage',
      data: {
        'zoneIds': zoneIds,
        'categoryIds': categoryIds,
      },
    );
    return InstitutionMember.fromJson(data as Map<String, dynamic>);
  }

  Future<void> rejectMember(int userId) async {
    await _apiClient.put(
      '/api/admin/members/$userId',
      data: {'approved': false},
    );
  }

  Future<List<ExternalAuthorityContact>> getExternalContacts() async {
    final data = await _apiClient.get('/api/admin/external-contacts');
    final list = data as List<dynamic>;
    return list
        .map(
          (item) =>
              ExternalAuthorityContact.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<ExternalAuthorityContact> createExternalContact({
    required int zoneId,
    int? categoryId,
    required String institutionName,
    required String email,
  }) async {
    final data = await _apiClient.post(
      '/api/admin/external-contacts',
      data: {
        'zoneId': zoneId,
        'categoryId': categoryId,
        'institutionName': institutionName.trim(),
        'email': email.trim(),
      },
    );
    return ExternalAuthorityContact.fromJson(data as Map<String, dynamic>);
  }

  Future<ExternalAuthorityContact> updateExternalContact(
    int id, {
    required int zoneId,
    int? categoryId,
    required String institutionName,
    required String email,
  }) async {
    final data = await _apiClient.put(
      '/api/admin/external-contacts/$id',
      data: {
        'zoneId': zoneId,
        'categoryId': categoryId,
        'institutionName': institutionName.trim(),
        'email': email.trim(),
      },
    );
    return ExternalAuthorityContact.fromJson(data as Map<String, dynamic>);
  }

  Future<void> deleteExternalContact(int id) async {
    await _apiClient.delete('/api/admin/external-contacts/$id');
  }
}
