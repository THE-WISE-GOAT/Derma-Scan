import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../models/analyze_result.dart';
import '../modules/app_config.dart';

class ApiException implements Exception {
  final String message;
  final bool canRetry;

  const ApiException(this.message, {this.canRetry = true});

  @override
  String toString() => message;
}

class ApiService {
  ApiService._();

  static const Duration analyzeTimeout = Duration(seconds: 30);
  static const Duration chatTimeout = Duration(seconds: 45);
  static const Duration healthTimeout = Duration(seconds: 8);

  static Future<Uri> _uri(String path) async {
    final base = await AppConfig.apiBaseUrl();
    return Uri.parse('$base$path');
  }

  static Future<AnalyzeResult> analyze({
    required Uint8List imageBytes,
    required String fileName,
    String userQuery = 'How can I treat this skin condition?',
  }) async {
    final uri = await _uri('/analyze');
    try {
      final request = http.MultipartRequest('POST', uri)
        ..fields['user_query'] = userQuery
        ..files.add(
          http.MultipartFile.fromBytes(
            'image',
            imageBytes,
            filename: fileName,
          ),
        );

      final streamed = await request.send().timeout(analyzeTimeout);
      final response = await http.Response.fromStream(streamed).timeout(
        analyzeTimeout,
      );

      if (response.statusCode != 200) {
        throw ApiException(
          _messageForStatus(response.statusCode, response.body),
          canRetry: response.statusCode >= 500,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException(
          'The server sent an unexpected response.',
          canRetry: false,
        );
      }

      final result = AnalyzeResult.fromJson(decoded);
      if (result.conditions.isEmpty && result.annotatedImage == null) {
        throw const ApiException(
          'The server returned no result. Try another photo.',
          canRetry: false,
        );
      }
      return result;
    } on TimeoutException {
      throw const ApiException(
        'The analysis took too long. Check your connection and try again.',
      );
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException(
        'Could not reach the server at ${uri.host}. Check the backend URL in Settings.',
      );
    }
  }

  static Future<String> chat({
    required List<Map<String, String>> messages,
  }) async {
    final uri = await _uri('/chat');
    try {
      final response = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'messages': messages}),
          )
          .timeout(chatTimeout);

      if (response.statusCode != 200) {
        throw ApiException(
          _messageForStatus(response.statusCode, response.body),
          canRetry: response.statusCode >= 500,
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map || decoded['reply'] == null) {
        throw const ApiException(
          'The assistant sent an unexpected response.',
          canRetry: false,
        );
      }
      return decoded['reply'].toString();
    } on TimeoutException {
      throw const ApiException(
        'The assistant took too long to answer. Please try again.',
      );
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException(
        'Could not reach the assistant at ${uri.host}. Check your connection.',
      );
    }
  }

  static Future<bool> checkHealth() async {
    final uri = await _uri('/health');
    try {
      final response = await http.get(uri).timeout(healthTimeout);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static String _messageForStatus(int status, String body) {
    switch (status) {
      case 400:
        return 'The photo was rejected. Use a clear JPG or PNG image.';
      case 413:
        return 'The photo is too large. Try a smaller image.';
      case 422:
        return 'The photo could not be read. Try another image.';
      case 429:
        return 'Too many requests. Wait a moment and try again.';
      case 503:
        return 'The server is starting up. Please try again in a moment.';
      default:
        if (status >= 500) {
          return 'The server had a problem. Please try again.';
        }
        return 'Request failed ($status).';
    }
  }
}
