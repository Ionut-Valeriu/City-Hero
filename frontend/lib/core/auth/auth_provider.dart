import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client.dart';
import 'auth_models.dart';
import 'auth_service.dart';

class AuthProvider extends ChangeNotifier {
  static const _tokenKey = 'cityhero_jwt_token';
  static const _userKey = 'cityhero_user_summary';

  final ApiClient _apiClient;
  final AuthService _authService;

  UserSummary? _user;
  String? _token;
  bool _initialized = false;
  bool _isLoading = false;

  AuthProvider({
    required this._apiClient,
    required this._authService,
    UserSummary? initialUser,
    String? initialToken,
    this._initialized = false,
  })  : _user = initialUser,
        _token = initialToken {
    _apiClient.setToken(initialToken);
    _apiClient.onUnauthorized = () {
      logout();
    };
  }

  UserSummary? get user => _user;
  String? get token => _token;
  bool get isAuthenticated => _user != null && _token != null;
  bool get isInitialized => _initialized;
  bool get isLoading => _isLoading;

  Future<void> initialize() async {
    if (_initialized) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final savedToken = prefs.getString(_tokenKey);
      final savedUserJson = prefs.getString(_userKey);

      if (savedToken != null &&
          savedToken.isNotEmpty &&
          savedUserJson != null) {
        _token = savedToken;
        _user = UserSummary.fromJson(
          jsonDecode(savedUserJson) as Map<String, dynamic>,
        );
        _apiClient.setToken(_token);
      }
    } catch (_) {
      await _clearSession();
    } finally {
      _initialized = true;
      notifyListeners();
    }
  }

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final result = await _authService.login(email: email, password: password);
      if (result.token != null && !result.pendingApproval) {
        await _saveSession(result.token!, result.user);
      }
      return result;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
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
    _isLoading = true;
    notifyListeners();

    try {
      final result = await _authService.register(
        accountType: accountType,
        fullName: fullName,
        email: email,
        password: password,
        institutionName: institutionName,
        fiscalCode: fiscalCode,
        requestedZoneIds: requestedZoneIds,
        requestedCategoryIds: requestedCategoryIds,
      );

      if (result.token != null && !result.pendingApproval) {
        await _saveSession(result.token!, result.user);
      }
      return result;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<UserSummary> updateProfile({required String fullName}) async {
    final updated = await _authService.updateProfile(fullName: fullName);
    if (_token != null) {
      await _saveSession(_token!, updated);
    } else {
      _user = updated;
    }
    notifyListeners();
    return updated;
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _authService.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  Future<void> logout() async {
    await _clearSession();
    notifyListeners();
  }

  Future<void> _saveSession(String token, UserSummary user) async {
    _token = token;
    _user = user;
    _apiClient.setToken(token);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
      await prefs.setString(_userKey, jsonEncode(user.toJson()));
    } catch (_) {
      // Safe fallback in test environments without SharedPreferences plugin
    }
  }

  Future<void> _clearSession() async {
    _token = null;
    _user = null;
    _apiClient.setToken(null);

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      await prefs.remove(_userKey);
    } catch (_) {
      // Safe fallback in test environments
    }
  }
}
