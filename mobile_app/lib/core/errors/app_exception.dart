/// Typed error thrown by the data layer for clear UI and spoken messages.
class AppException implements Exception {
  const AppException(
    this.message, {
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final bool isNetworkError;

  @override
  String toString() => message;
}
