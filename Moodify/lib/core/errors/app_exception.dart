/// Structured exception for API, network, camera, and audio failures.
class AppException implements Exception {
  AppException(this.message, {this.statusCode, this.isUnauthorized = false});

  final String message;
  final int? statusCode;
  final bool isUnauthorized;

  @override
  String toString() => message;
}
