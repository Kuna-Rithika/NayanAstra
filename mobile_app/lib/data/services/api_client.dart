import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/errors/app_exception.dart';

/// Thin HTTP client wrapping JSON and multipart calls to the FastAPI backend.
class ApiClient {
  ApiClient({
    http.Client? httpClient,
    this.timeout = AppConfig.requestTimeout,
  })  : _client = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  final http.Client _client;
  final bool _ownsClient;
  final Duration timeout;

  Future<Map<String, dynamic>> getJson(Uri uri) async {
    try {
      final response = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(timeout);
      return _decodeResponse(response);
    } on TimeoutException {
      throw const AppException(
        'Server timed out. Make sure the FastAPI backend is running and reachable.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AppException(
        'Cannot reach the server. Check your Wi-Fi connection and Server URL.',
        isNetworkError: true,
      );
    }
  }

  Future<Map<String, dynamic>> postJson(
    Uri uri,
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _client
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
      return _decodeResponse(response);
    } on TimeoutException {
      throw const AppException(
        'Server timed out while waiting for a navigation direction.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AppException(
        'Cannot reach the server. Check your Wi-Fi connection and Server URL.',
        isNetworkError: true,
      );
    }
  }

  /// Sends a camera frame as `multipart/form-data` (used starting Day 5).
  Future<Map<String, dynamic>> postMultipartFrame(
    Uri uri, {
    required Uint8List imageBytes,
    required String filename,
    Map<String, String> fields = const {},
  }) async {
    try {
      final request = http.MultipartRequest('POST', uri)
        ..headers['Accept'] = 'application/json'
        ..fields.addAll(fields)
        ..files.add(
          http.MultipartFile.fromBytes(
            'image',
            imageBytes,
            filename: filename,
          ),
        );

      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed).timeout(timeout);
      return _decodeResponse(response);
    } on TimeoutException {
      throw const AppException(
        'Server timed out while uploading the camera frame.',
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const AppException(
        'Cannot reach the server to upload the camera frame.',
        isNetworkError: true,
      );
    }
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    final statusCode = response.statusCode;
    final bodyText = utf8.decode(response.bodyBytes, allowMalformed: true);

    if (statusCode >= 200 && statusCode < 300) {
      final decoded = _tryDecodeObject(bodyText);
      if (decoded == null) {
        throw AppException(
          'Server returned an unexpected response format.',
          statusCode: statusCode,
        );
      }
      return decoded;
    }

    final detail = _extractErrorDetail(bodyText);
    final message = detail ?? 'Server error (HTTP $statusCode).';
    throw AppException(message, statusCode: statusCode);
  }

  Map<String, dynamic>? _tryDecodeObject(String raw) {
    if (raw.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  /// Extracts FastAPI's `detail` string or Pydantic error list cleanly.
  String? _extractErrorDetail(String raw) {
    final decoded = _tryDecodeObject(raw);
    if (decoded == null) {
      return null;
    }
    final detail = decoded['detail'];
    if (detail is String && detail.trim().isNotEmpty) {
      return detail.trim();
    }
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map<String, dynamic> && first['msg'] is String) {
        return first['msg'] as String;
      }
    }
    return null;
  }

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }
}
