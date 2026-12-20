import 'package:flutter/foundation.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../models/user_model.dart';
import '../services/auth_service.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// Manages user session, JWT persistence, login, signup, and logout.
class AuthProvider extends ChangeNotifier {
  AuthProvider({
    required this._apiClient,
    required this._authService,
  }) {
    _apiClient.onUnauthorized = _handleUnauthorized;
  }

  final ApiClient _apiClient;
  final AuthService _authService;

  AuthStatus _status = AuthStatus.unknown;
  UserModel? _user;
  bool _isLoading = false;
  String? _errorMessage;
  VoidCallback? onSessionCleared;

  AuthStatus get status => _status;
  UserModel? get user => _user;
  bool get isAuthenticated => _status == AuthStatus.authenticated;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  void clearError() {
    if (_errorMessage != null) {
      _errorMessage = null;
      notifyListeners();
    }
  }

  Future<void> checkAuthStatus() async {
    _errorMessage = null;
    try {
      final token = await _apiClient.getToken();
      if (token == null || token.isEmpty) {
        _user = null;
        _status = AuthStatus.unauthenticated;
        notifyListeners();
        return;
      }
      _user = await _authService.fetchMe();
      _status = AuthStatus.authenticated;
    } catch (_) {
      await _apiClient.clearToken();
      _user = null;
      _status = AuthStatus.unauthenticated;
    }
    notifyListeners();
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final result = await _authService.login(email: email, password: password);
      await _apiClient.saveToken(result.token);
      _user = result.user;
      _status = AuthStatus.authenticated;
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Unable to sign in: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> signup({
    required String name,
    required String email,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    try {
      final result = await _authService.register(
        name: name,
        email: email,
        password: password,
      );
      await _apiClient.saveToken(result.token);
      _user = result.user;
      _status = AuthStatus.authenticated;
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      return false;
    } catch (e) {
      _errorMessage = 'Unable to create account: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshProfile() async {
    try {
      _user = await _authService.fetchMe();
      notifyListeners();
    } catch (_) {
      // Keep existing cached user if refresh fails transiently.
    }
  }

  Future<bool> updateProfile(String name) async {
    _errorMessage = null;
    try {
      _user = await _authService.updateProfile(name: name);
      notifyListeners();
      return true;
    } on AppException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Unable to update profile: $e';
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await _apiClient.clearToken();
    _user = null;
    _status = AuthStatus.unauthenticated;
    _errorMessage = null;
    onSessionCleared?.call();
    notifyListeners();
  }

  void _handleUnauthorized() {
    _apiClient.clearToken();
    _user = null;
    _status = AuthStatus.unauthenticated;
    onSessionCleared?.call();
    notifyListeners();
  }
}
