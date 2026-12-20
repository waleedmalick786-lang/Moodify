import '../../../core/errors/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/user_model.dart';

class AuthResult {
  const AuthResult({required this.token, required this.user});

  final String token;
  final UserModel user;
}

/// Handles REST authentication calls against the NestJS backend.
class AuthService {
  AuthService(this._apiClient);

  final ApiClient _apiClient;

  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final data = await _apiClient.post(
      ApiEndpoints.login,
      requiresAuth: false,
      body: {
        'email': email.trim(),
        'password': password,
      },
    );
    return _parseAuthResponse(data);
  }

  Future<AuthResult> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final data = await _apiClient.post(
      ApiEndpoints.register,
      requiresAuth: false,
      body: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
      },
    );
    return _parseAuthResponse(data);
  }

  Future<UserModel> fetchMe() async {
    final data = await _apiClient.get(ApiEndpoints.me);
    if (data is Map<String, dynamic>) {
      final userJson = data['user'] is Map<String, dynamic>
          ? data['user'] as Map<String, dynamic>
          : data;
      return UserModel.fromJson(userJson);
    }
    throw AppException('Unexpected profile response from server.');
  }

  Future<UserModel> updateProfile({required String name}) async {
    final data = await _apiClient.patch(
      ApiEndpoints.userProfile,
      body: {'name': name.trim()},
    );
    if (data is Map<String, dynamic>) {
      final userJson = data['user'] is Map<String, dynamic>
          ? data['user'] as Map<String, dynamic>
          : data;
      return UserModel.fromJson(userJson);
    }
    throw AppException('Unexpected profile update response from server.');
  }

  AuthResult _parseAuthResponse(dynamic data) {
    if (data is! Map<String, dynamic>) {
      throw AppException('Unexpected authentication response.');
    }
    final token = (data['accessToken'] ??
            data['access_token'] ??
            data['token'] ??
            '')
        .toString();
    if (token.isEmpty) {
      throw AppException('Authentication token missing in server response.');
    }
    final rawUser = data['user'];
    final user = rawUser is Map<String, dynamic>
        ? UserModel.fromJson(rawUser)
        : UserModel.fromJson(data);
    return AuthResult(token: token, user: user);
  }
}
