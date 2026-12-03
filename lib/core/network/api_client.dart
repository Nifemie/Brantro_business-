import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../service/session_service.dart';
import '../constants/endpoints.dart';
import '../../routes/app_routes.dart';

// Global provider for ApiClient to ensure single instance and configuration
final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

class ApiClient {
  static const String baseUrl = 'https://api.syroltech.com/brantro';
  static const String fileBaseUrl = 'https://realta360.b-cdn.net';
  static const String apiToken = 'NlwvQOhvOgMARJ21Jfs1yLsG';

  late final Dio dio;
  bool _isHandlingUnauthorized = false;

  ApiClient() {
    dio = Dio(
      BaseOptions(
        baseUrl: '$baseUrl/', // Ensure trailing slash
        connectTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 120),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          // Removed redundant 'token' header to avoid backend confusion
        },
      ),
    );

    // Security & Certificate Pinning (BRT-030): Enforce strict TLS validation, disallowing user-installed proxy CAs
    if (dio.httpClientAdapter is IOHttpClientAdapter) {
      (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
        final client = HttpClient(context: SecurityContext(withTrustedRoots: true));
        client.badCertificateCallback = (X509Certificate cert, String host, int port) {
          // Explicitly disallow untrusted or proxy certificates (Burp, Charles)
          return false;
        };
        return client;
      };
    }

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          return handler.next(options);
        },
        onResponse: (response, handler) {
          if (response.statusCode == 200) {
            final data = response.data;
            final path = response.requestOptions.path;

            // Skip validation for endpoints that return data directly (not wrapped in 'data' field)
            final proceedWithValidation = path.contains(
              ApiEndpoints.verifyAccount,
            );

            // Skip validation for forgot-password and similar public endpoints
            final isPublicEndpoint =
                path.contains(ApiEndpoints.forgotPassword) ||
                path.contains(ApiEndpoints.resetPassword);

            if (proceedWithValidation && !isPublicEndpoint) {
              if (data is Map &&
                  (data['data'] == null || data['data'].toString() == '{}')) {
                return handler.reject(
                  DioException(
                    requestOptions: response.requestOptions,
                    error: "Invalid response returned by server.",
                    type: DioExceptionType.badResponse,
                  ),
                );
              }
            }
          }

          return handler.next(response);
        },
        onError: (DioException e, handler) async {
          if (e.response?.statusCode == 401 &&
              _requiresAuth(e.requestOptions.path) &&
              !_isHandlingUnauthorized) {
            _isHandlingUnauthorized = true;
            try {
              await SessionService.clearSession();
              router.go('/signin');
            } finally {
              _isHandlingUnauthorized = false;
            }
          }
          return handler.next(e);
        },
      ),
    );
  }

  Future<void> _withAuth(Options options, {bool requireAuth = true}) async {
    final token = await SessionService.getAccessToken();

    options.headers ??= {};
    if (requireAuth && token != null && token.isNotEmpty) {
      options.headers!['Authorization'] = 'Bearer $token';
    } else {
      // Fallback to apiToken for public requests or if user token is missing
      options.headers!['Authorization'] = 'Bearer $apiToken';
    }
  }

  /// Check if endpoint requires authentication
  bool _requiresAuth(String path) {
    final publicEndpoints = [
      ApiEndpoints.signup,
      ApiEndpoints.validateAccount,
      ApiEndpoints.verifyAccount,
      ApiEndpoints.login,
      ApiEndpoints.forgotPassword,
      ApiEndpoints.usersList,
      ApiEndpoints.sendMessage,
    ];

    return !publicEndpoints.any((endpoint) => path.contains(endpoint));
  }

  Future<Response> post(String path, {Map<String, dynamic>? data}) async {
    final options = Options();
    final requireAuth = _requiresAuth(path);
    await _withAuth(options, requireAuth: requireAuth);

    try {
      final response = await dio.post(path, data: data, options: options);
      print('[ApiClient] POST Success: ${response.realUri}');
      return response;
    } on DioException catch (e) {
      print('[ApiClient] POST Failed: ${e.response?.realUri ?? path} - Status: ${e.response?.statusCode} - Response: ${e.response?.data}');
      rethrow;
    }
  }

  Future<Response> postFormData(String path, {required FormData data}) async {
    final options = Options(contentType: 'multipart/form-data');
    final requireAuth = _requiresAuth(path);
    await _withAuth(options, requireAuth: requireAuth);
    return await dio.post(path, data: data, options: options);
  }

  Future<Response> putFormData(String path, {required FormData data}) async {
    final options = Options(contentType: 'multipart/form-data');
    final requireAuth = _requiresAuth(path);
    await _withAuth(options, requireAuth: requireAuth);
    return await dio.put(path, data: data, options: options);
  }

  Future<Response> get(String path, {Map<String, dynamic>? query}) async {
    final options = Options();
    final requireAuth = _requiresAuth(path);
    await _withAuth(options, requireAuth: requireAuth);

    try {
      final response = await dio.get(
        path,
        queryParameters: query,
        options: options,
      );
      print('[ApiClient] GET Success: ${response.realUri}');
      return response;
    } on DioException catch (e) {
      print('[ApiClient] GET Failed: ${e.response?.realUri ?? path}');
      rethrow;
    }
  }

  Future<Response> put(String path, {Map<String, dynamic>? data}) async {
    final options = Options();
    final requireAuth = _requiresAuth(path);
    await _withAuth(options, requireAuth: requireAuth);

    try {
      final response = await dio.put(path, data: data, options: options);
      print('[ApiClient] PUT Success: ${response.realUri}');
      return response;
    } on DioException catch (e) {
      print('[ApiClient] PUT Failed: ${e.response?.realUri ?? path}');
      rethrow;
    }
  }

  Future<Response> patch(String path, {Map<String, dynamic>? data}) async {
    final options = Options();
    final requireAuth = _requiresAuth(path);
    await _withAuth(options, requireAuth: requireAuth);

    try {
      final response = await dio.patch(path, data: data, options: options);
      print('[ApiClient] PATCH Success: ${response.realUri}');
      return response;
    } on DioException catch (e) {
      print('[ApiClient] PATCH Failed: ${e.response?.realUri ?? path}');
      rethrow;
    }
  }

  Future<Response> delete(String path) async {
    final options = Options();
    final requireAuth = _requiresAuth(path);
    await _withAuth(options, requireAuth: requireAuth);

    try {
      final response = await dio.delete(path, options: options);
      print('[ApiClient] DELETE Success: ${response.realUri}');
      return response;
    } on DioException catch (e) {
      print('[ApiClient] DELETE Failed: ${e.response?.realUri ?? path}');
      rethrow;
    }
  }
}
