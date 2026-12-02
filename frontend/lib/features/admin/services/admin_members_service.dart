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

  Future<InstitutionMember> approveMember(int userId) async {
    final data = await _apiClient.put(
      '/api/admin/members/$userId',
      data: {'approved': true},
    );
    return InstitutionMember.fromJson(data as Map<String, dynamic>);
  }

  Future<void> rejectMember(int userId) async {
    await _apiClient.put(
      '/api/admin/members/$userId',
      data: {'approved': false},
    );
  }
}
