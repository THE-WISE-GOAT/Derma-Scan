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

/// Stages shown in the scan progress bar.
enum AnalyzeStage { preparing, waking, processing, done }

class AnalyzeProgress {
  final AnalyzeStage stage;
  final String message;
  final double value;

  const AnalyzeProgress(this.stage, this.message, this.value);
}

class HealthInfo {
  final bool reachable;
  final String status;
  final bool detector;
  final bool severityModel;
  final bool vectorStore;
  final bool llmConfigured;
  final String llmModel;
  final String version;

  const HealthInfo({
    required this.reachable,
    this.status = 'unreachable',
    this.detector = false,
    this.severityModel = false,
    this.vectorStore = false,
    this.llmConfigured = false,
    this.llmModel = '',
    this.version = '',
  });

  String get summary {
    if (!reachable) return 'Health status could not be confirmed';
    final models = <String>[
      if (detector) 'detector',
      if (severityModel) 'severity',
      if (vectorStore) 'knowledge base',
      if (llmConfigured) 'assistant',
    ];
    final ready = models.isEmpty ? 'no models loaded' : models.join(', ');
    final model = llmModel.isEmpty ? '' : ' - $llmModel';
    return '$status ($ready)$model';
  }
}

class ApiService {
  ApiService._();

  static const Duration analyzeTimeout = Duration(seconds: 90);
  static const Duration chatTimeout = Duration(seconds: 90);
  static const Duration healthTimeout = Duration(seconds: 45);

  /// The free host needs time to wake. Tell the user after this delay.
  static const Duration coldStartDelay = Duration(seconds: 4);

  static Future<Uri> _uri(String path) async {
    final base = await AppConfig.apiBaseUrl();
    return Uri.parse('$base$path');
  }

  static Future<AnalyzeResult> analyze({
    required Uint8List imageBytes,
    required String fileName,
    String userQuery = 'How can I treat this skin condition?',
    void Function(AnalyzeProgress)? onProgress,
  }) async {
    final uri = await _uri('/analyze');
    onProgress?.call(
      const AnalyzeProgress(
        AnalyzeStage.preparing,
        'Preparing your photo...',
        0.15,
      ),
    );

    final coldTimer = Timer(coldStartDelay, () {
      onProgress?.call(
        const AnalyzeProgress(
          AnalyzeStage.waking,
          'Backend may take up to ~45s to wake from sleep on free hosting. '
          'Please keep this screen open.',
          0.45,
        ),
      );
    });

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
      coldTimer.cancel();
      onProgress?.call(
        const AnalyzeProgress(
          AnalyzeStage.processing,
          'Analysing the image and building your advice...',
          0.8,
        ),
      );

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
      onProgress?.call(
        const AnalyzeProgress(AnalyzeStage.done, 'Result ready.', 1),
      );
      return result;
    } on TimeoutException {
      throw const ApiException(
        'The analysis took too long. The server may still be waking up. '
        'Please try again.',
      );
    } on ApiException {
      rethrow;
    } catch (error) {
      throw ApiException(
        'Could not reach the server at ${uri.host}. Check your connection '
        'and the backend URL in Settings.',
      );
    } finally {
      coldTimer.cancel();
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

  static Future<HealthInfo> fetchHealth() async {
    final uri = await _uri('/health');
    try {
      final response = await http.get(uri).timeout(healthTimeout);
      if (response.statusCode != 200) {
        return const HealthInfo(reachable: false);
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const HealthInfo(reachable: false);
      }
      return HealthInfo(
        reachable: true,
        status: (decoded['status'] ?? 'unknown').toString(),
        detector: decoded['detector'] == true,
        severityModel: decoded['severity_model'] == true,
        vectorStore: decoded['vector_store'] == true,
        llmConfigured: decoded['llm_configured'] == true,
        llmModel: (decoded['llm_model'] ?? '').toString(),
        version: (decoded['version'] ?? '').toString(),
      );
    } catch (_) {
      return const HealthInfo(reachable: false);
    }
  }

  static Future<bool> checkHealth() async {
    final info = await fetchHealth();
    return info.reachable;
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
