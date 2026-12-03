import 'package:dio/dio.dart';

class ApiException implements Exception {
  final int? statusCode;
  final String code;
  final String message;
  final Map<String, List<String>>? fieldErrors;

  const ApiException({
    this.statusCode,
    required this.code,
    required this.message,
    this.fieldErrors,
  });

  @override
  String toString() => message;
}

/// Centralized HTTP/JWT client for all JSON communication with the CityHero REST API.
class ApiClient {
  final Dio _dio;
  String? _token;
  void Function()? onUnauthorized;

  ApiClient({
    required String baseUrl,
    Dio? dio,
    this.onUnauthorized,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 15),
                headers: const {
                  'Content-Type': 'application/json',
                  'Accept': 'application/json',
                },
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (_token != null && _token!.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $_token';
          }
          handler.next(options);
        },
        onError: (error, handler) {
          if (error.response?.statusCode == 401 && _token != null) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );
  }

  void setToken(String? token) {
    _token = token;
  }

  String? get token => _token;

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
      );
      return response.data;
    } on DioException catch (e) {
      throw _mapException(e);
    }
  }

  Future<dynamic> post(String path, {Object? data}) async {
    try {
      final response = await _dio.post<dynamic>(path, data: data);
      return response.data;
    } on DioException catch (e) {
      throw _mapException(e);
    }
  }

  Future<dynamic> put(String path, {Object? data}) async {
    try {
      final response = await _dio.put<dynamic>(path, data: data);
      return response.data;
    } on DioException catch (e) {
      throw _mapException(e);
    }
  }

  ApiException _mapException(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;

    if (data is Map<String, dynamic>) {
      final code = data['code'] as String? ?? 'API_ERROR';
      final message = data['message'] as String? ??
          'A apărut o eroare la comunicarea cu serverul.';
      Map<String, List<String>>? fieldErrors;
      final rawErrors = data['errors'];
      if (rawErrors is Map<String, dynamic>) {
        fieldErrors = rawErrors.map(
          (key, value) => MapEntry(
            key,
            value is List
                ? value.map((item) => item.toString()).toList()
                : [value.toString()],
          ),
        );
      }

      return ApiException(
        statusCode: status,
        code: code,
        message: message,
        fieldErrors: fieldErrors,
      );
    }

    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.connectionError) {
      return const ApiException(
        code: 'NETWORK_ERROR',
        message: 'Nu s-a putut stabili conexiunea cu serverul CityHero.',
      );
    }

    return ApiException(
      statusCode: status,
      code: 'UNKNOWN_ERROR',
      message: e.message ?? 'A apărut o eroare neașteptată.',
    );
  }
}
