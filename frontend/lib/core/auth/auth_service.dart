import '../network/api_client.dart';
import 'auth_models.dart';

class AuthService {
  final ApiClient _apiClient;

  AuthService(this._apiClient);

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final data = await _apiClient.post(
      '/api/auth/login',
      data: {
        'email': email.trim(),
        'password': password,
      },
    );
    return AuthResult.fromJson(data as Map<String, dynamic>);
  }

  Future<AuthResult> register({
    required String accountType,
    required String fullName,
    required String email,
    required String password,
    String? institutionName,
    String? fiscalCode,
    List<int>? requestedZoneIds,
    List<int>? requestedCategoryIds,
  }) async {
    final payload = <String, dynamic>{
      'accountType': accountType,
      'fullName': fullName.trim(),
      'email': email.trim(),
      'password': password,
      'institutionName': institutionName?.trim(),
      'fiscalCode': fiscalCode?.trim(),
    };
    if (requestedZoneIds != null && requestedZoneIds.isNotEmpty) {
      payload['requestedZoneIds'] = requestedZoneIds;
    }
    if (requestedCategoryIds != null && requestedCategoryIds.isNotEmpty) {
      payload['requestedCategoryIds'] = requestedCategoryIds;
    }
    final data = await _apiClient.post(
      '/api/auth/register',
      data: payload,
    );
    return AuthResult.fromJson(data as Map<String, dynamic>);
  }

  Future<UserSummary> me() async {
    final data = await _apiClient.get('/api/auth/me');
    return UserSummary.fromJson(data as Map<String, dynamic>);
  }

  Future<UserSummary> updateProfile({required String fullName}) async {
    final data = await _apiClient.put(
      '/api/account/profile',
      data: {'fullName': fullName.trim()},
    );
    return UserSummary.fromJson(data as Map<String, dynamic>);
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _apiClient.put(
      '/api/account/password',
      data: {
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
    );
  }
}
