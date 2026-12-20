import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/app_config.dart';
import '../errors/app_exception.dart';

/// Centralized HTTP client for all NestJS backend communication.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    FlutterSecureStorage? secureStorage,
  })  : _httpClient = httpClient ?? http.Client(),
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  static const String _tokenKey = 'moodify_jwt_token';
  static const String _baseUrlPrefKey = 'moodify_api_base_url';
  static const Duration _timeout = Duration(seconds: 20);

  final http.Client _httpClient;
  final FlutterSecureStorage _secureStorage;

  String? _cachedBaseUrl;
  VoidCallback? onUnauthorized;

  Future<String> getBaseUrl() async {
    if (_cachedBaseUrl != null && _cachedBaseUrl!.isNotEmpty) {
      return _cachedBaseUrl!;
    }
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_baseUrlPrefKey);
    _cachedBaseUrl =
        (saved != null && saved.trim().isNotEmpty) ? saved.trim() : AppConfig.defaultBaseUrl;
    return _cachedBaseUrl!;
  }

  Future<void> setBaseUrl(String url) async {
    final normalized = url.trim().replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    if (normalized.isEmpty) {
      await prefs.remove(_baseUrlPrefKey);
      _cachedBaseUrl = AppConfig.defaultBaseUrl;
    } else {
      await prefs.setString(_baseUrlPrefKey, normalized);
      _cachedBaseUrl = normalized;
    }
  }

  Future<void> saveToken(String token) async {
    await _secureStorage.write(key: _tokenKey, value: token);
  }

  Future<String?> getToken() async {
    return _secureStorage.read(key: _tokenKey);
  }

  Future<void> clearToken() async {
    await _secureStorage.delete(key: _tokenKey);
  }

  Future<dynamic> get(
    String path, {
    Map<String, String>? queryParams,
    bool requiresAuth = true,
  }) async {
    final uri = await _buildUri(path, queryParams);
    final headers = await _buildHeaders(requiresAuth: requiresAuth);
    return _send(() => _httpClient.get(uri, headers: headers));
  }

  Future<dynamic> post(
    String path, {
    Object? body,
    bool requiresAuth = true,
  }) async {
    final uri = await _buildUri(path);
    final headers = await _buildHeaders(requiresAuth: requiresAuth);
    return _send(
      () => _httpClient.post(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<dynamic> patch(
    String path, {
    Object? body,
    bool requiresAuth = true,
  }) async {
    final uri = await _buildUri(path);
    final headers = await _buildHeaders(requiresAuth: requiresAuth);
    return _send(
      () => _httpClient.patch(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<dynamic> postMultipartFile(
    String path, {
    required String fieldName,
    required String filePath,
    bool requiresAuth = true,
  }) async {
    final uri = await _buildUri(path);
    final request = http.MultipartRequest('POST', uri);
    if (requiresAuth) {
      final token = await getToken();
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
    }
    final lower = filePath.toLowerCase();
    final mediaType = lower.endsWith('.png')
        ? MediaType('image', 'png')
        : lower.endsWith('.webp')
            ? MediaType('image', 'webp')
            : MediaType('image', 'jpeg');
    request.files.add(
      await http.MultipartFile.fromPath(
        fieldName,
        filePath,
        contentType: mediaType,
      ),
    );

    try {
      final streamed =
          await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      return _handleResponse(response);
    } on TimeoutException {
      throw AppException('Request timed out. Please check your connection.');
    } on SocketException {
      throw AppException(
        'Cannot reach the Moodify server. Verify your network or backend URL in Settings.',
      );
    } on http.ClientException catch (e) {
      throw AppException('Network error: ${e.message}');
    }
  }

  Future<dynamic> delete(
    String path, {
    Object? body,
    bool requiresAuth = true,
  }) async {
    final uri = await _buildUri(path);
    final headers = await _buildHeaders(requiresAuth: requiresAuth);
    return _send(
      () => _httpClient.delete(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
    );
  }

  Future<Uri> _buildUri(String path, [Map<String, String>? queryParams]) async {
    final base = await getBaseUrl();
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$base$cleanPath');
    if (queryParams == null || queryParams.isEmpty) return uri;
    return uri.replace(queryParameters: queryParams);
  }

  Future<Map<String, String>> _buildHeaders({required bool requiresAuth}) async {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (requiresAuth) {
      final token = await getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<dynamic> _send(Future<http.Response> Function() requestFn) async {
    try {
      final response = await requestFn().timeout(_timeout);
      return _handleResponse(response);
    } on TimeoutException {
      throw AppException('Request timed out. Please check your connection.');
    } on SocketException {
      throw AppException(
        'Cannot reach the Moodify server. Verify your network or backend URL in Settings.',
      );
    } on http.ClientException catch (e) {
      throw AppException('Network error: ${e.message}');
    }
  }

  dynamic _handleResponse(http.Response response) {
    dynamic decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(response.body);
      } catch (_) {
        decoded = response.body;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (decoded is Map<String, dynamic> &&
          decoded['success'] == true &&
          decoded.containsKey('data')) {
        return decoded['data'];
      }
      return decoded;
    }

    if (response.statusCode == 401) {
      onUnauthorized?.call();
      throw AppException(
        _extractMessage(decoded) ?? 'Session expired. Please sign in again.',
        statusCode: 401,
        isUnauthorized: true,
      );
    }

    throw AppException(
      _extractMessage(decoded) ?? 'Server error (${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  String? _extractMessage(dynamic decoded) {
    if (decoded is Map<String, dynamic>) {
      final msg = decoded['message'];
      if (msg is String && msg.isNotEmpty) return msg;
      if (msg is List && msg.isNotEmpty) return msg.first.toString();
      final err = decoded['error'];
      if (err is String && err.isNotEmpty) return err;
    }
    return null;
  }
}
