import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:frontend/config/app_config.dart';
import 'package:frontend/core/utils/file_upload_helper.dart';

class ApiService {
  static String get baseUrl => AppConfig.baseUrl;
  static const Duration timeout = Duration(seconds: 65);

  /// Extracts a human-readable error message from JSON responses (including Zod objects).
  Exception _extractErrorException(String body, int statusCode) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is String && err.trim().isNotEmpty) {
          return Exception(err.trim());
        }
        if (err is Map) {
          final issues = err['issues'] ?? err['errors'];
          if (issues is List && issues.isNotEmpty) {
            final first = issues.first;
            if (first is Map && first['message'] != null) {
              return Exception(first['message'].toString());
            }
          }
          final rawMsg = err['message'];
          if (rawMsg is String && rawMsg.trim().isNotEmpty) {
            try {
              final nested = jsonDecode(rawMsg);
              if (nested is List && nested.isNotEmpty && nested.first is Map) {
                final m = nested.first['message'];
                if (m != null) return Exception(m.toString());
              }
            } catch (_) {}
          }
        }
        final fallback = decoded['msg'] ?? decoded['message'];
        if (fallback != null && fallback.toString().trim().isNotEmpty) {
          return Exception(fallback.toString().trim());
        }
      }
    } catch (_) {}
    return Exception('Error: $statusCode${body.isNotEmpty ? ' - $body' : ''}');
  }

  /// Submit consultation form with optional file (multipart). [fileBytes] and [fileName] can be null if no file.
  Future<Map<String, dynamic>> postForm(
    String endpoint,
    Map<String, String> fields, {
    String? token,
    List<int>? fileBytes,
    String? fileName,
    String fileFieldName = 'patientForm',
  }) async {
    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse("$baseUrl$endpoint"),
      );
      if (token != null && token.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $token';
      }
      for (final e in fields.entries) {
        request.fields[e.key] = e.value;
      }
      if (fileBytes != null && fileBytes.isNotEmpty && fileName != null && fileName.isNotEmpty) {
        request.files.add(http.MultipartFile.fromBytes(
          fileFieldName,
          fileBytes,
          filename: fileName,
          contentType: MediaType.parse(inferMimeType(fileName)),
        ));
      }
      final streamed = await request.send().timeout(
        timeout,
        onTimeout: () {
          throw Exception(
            'Request timeout - backend may be starting up, please try again',
          );
        },
      );
      final response = await http.Response.fromStream(streamed);

      if (response.statusCode >= 400) {
        throw _extractErrorException(response.body, response.statusCode);
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> post(
    String endpoint,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse("$baseUrl$endpoint"),
            headers: {
              "Content-Type": "application/json",
              if (token != null) "Authorization": "Bearer $token",
            },
            body: jsonEncode(body),
          )
          .timeout(
            timeout,
            onTimeout: () {
              throw Exception(
                'Request timeout - backend may be starting up, please try again',
              );
            },
          );

      if (response.statusCode >= 400) {
        throw _extractErrorException(response.body, response.statusCode);
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data;
    } catch (e) {
      rethrow;
    }
  }

  Future<dynamic> get(String endpoint, {String? token}) async {
    try {
      final response = await http
          .get(
            Uri.parse("$baseUrl$endpoint"),
            headers: {
              "Content-Type": "application/json",
              if (token != null) "Authorization": "Bearer $token",
            },
          )
          .timeout(
            timeout,
            onTimeout: () {
              throw Exception(
                'Request timeout - backend may be starting up, please try again',
              );
            },
          );

      if (response.statusCode >= 400) {
        throw _extractErrorException(response.body, response.statusCode);
      }

      final data = jsonDecode(response.body);
      return data;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> put(
    String endpoint,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    try {
      final response = await http
          .put(
            Uri.parse("$baseUrl$endpoint"),
            headers: {
              "Content-Type": "application/json",
              if (token != null) "Authorization": "Bearer $token",
            },
            body: jsonEncode(body),
          )
          .timeout(
            timeout,
            onTimeout: () {
              throw Exception(
                'Request timeout - backend may be starting up, please try again',
              );
            },
          );

      if (response.statusCode >= 400) {
        throw _extractErrorException(response.body, response.statusCode);
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> patch(
    String endpoint,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    try {
      final response = await http
          .patch(
            Uri.parse("$baseUrl$endpoint"),
            headers: {
              "Content-Type": "application/json",
              if (token != null) "Authorization": "Bearer $token",
            },
            body: jsonEncode(body),
          )
          .timeout(
            timeout,
            onTimeout: () {
              throw Exception(
                'Request timeout - backend may be starting up, please try again',
              );
            },
          );

      if (response.statusCode >= 400) {
        throw _extractErrorException(response.body, response.statusCode);
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data;
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>> delete(
    String endpoint, {
    String? token,
  }) async {
    try {
      final response = await http
          .delete(
            Uri.parse("$baseUrl$endpoint"),
            headers: {
              "Content-Type": "application/json",
              if (token != null) "Authorization": "Bearer $token",
            },
          )
          .timeout(
            timeout,
            onTimeout: () {
              throw Exception(
                'Request timeout - backend may be starting up, please try again',
              );
            },
          );

      if (response.statusCode >= 400) {
        throw _extractErrorException(response.body, response.statusCode);
      }

      if (response.body.isEmpty) return {'ok': true};
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      rethrow;
    }
  }
}
