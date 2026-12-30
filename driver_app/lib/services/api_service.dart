import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';

/// Centralized HTTP client that auto-attaches JWT Bearer token.
class ApiService {
  static const String _tokenKey = 'jwt_token';
  static const String _refreshKey = 'refresh_token';

  // ─── Token Management ───

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_refreshKey);
  }

  static Future<bool> isLoggedIn() async {
    final token = await getToken();
    return token != null && token.isNotEmpty;
  }

  static Future<void> saveRefreshToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_refreshKey, token);
  }

  static Future<String?> getRefreshToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_refreshKey);
  }

  static const Duration _timeout = Duration(seconds: 20);
  static Future<bool>? _refreshFuture;

  /// Silently exchange the refresh token for a new access token.
  /// Single-flight locked so concurrent 401s share one refresh call.
  static Future<bool> refreshAccessToken() {
    _refreshFuture ??= _doRefresh().whenComplete(() => _refreshFuture = null);
    return _refreshFuture!;
  }

  static Future<bool> _doRefresh() async {
    final refreshToken = await getRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final encoded = Uri.encodeQueryComponent(refreshToken);
      final url = Uri.parse(
        '${ApiConfig.baseUrl}${ApiConfig.refreshToken}?refreshToken=$encoded',
      );
      final response = await http.post(url).timeout(_timeout);
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        await saveToken(data['token'] as String);
        if (data['refreshToken'] != null) {
          await saveRefreshToken(data['refreshToken'] as String);
        }
        return true;
      }
      if (response.statusCode == 400 || response.statusCode == 401) {
        await clearToken();
      }
    } catch (_) {}
    return false;
  }

  // ─── Headers ───

  static Future<Map<String, String>> _headers({bool auth = true}) async {
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (auth) {
      final token = await getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  // ─── HTTP Methods (with 401 auto-retry via refresh token) ───

  static Future<http.Response> get(String path, {bool auth = true}) async {
    final url = Uri.parse('${ApiConfig.baseUrl}$path');
    var response = await http
        .get(url, headers: await _headers(auth: auth))
        .timeout(_timeout);
    if (response.statusCode == 401 && auth && await refreshAccessToken()) {
      response = await http
          .get(url, headers: await _headers(auth: auth))
          .timeout(_timeout);
    }
    return response;
  }

  static Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}$path');
    final encodedBody = body != null ? jsonEncode(body) : null;
    var response = await http
        .post(url, headers: await _headers(auth: auth), body: encodedBody)
        .timeout(_timeout);
    if (response.statusCode == 401 && auth && await refreshAccessToken()) {
      response = await http
          .post(url, headers: await _headers(auth: auth), body: encodedBody)
          .timeout(_timeout);
    }
    return response;
  }

  static Future<http.Response> put(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}$path');
    final encodedBody = body != null ? jsonEncode(body) : null;
    var response = await http
        .put(url, headers: await _headers(auth: auth), body: encodedBody)
        .timeout(_timeout);
    if (response.statusCode == 401 && auth && await refreshAccessToken()) {
      response = await http
          .put(url, headers: await _headers(auth: auth), body: encodedBody)
          .timeout(_timeout);
    }
    return response;
  }

  static Future<http.Response> patch(
    String path, {
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}$path');
    final encodedBody = body != null ? jsonEncode(body) : null;
    var response = await http
        .patch(url, headers: await _headers(auth: auth), body: encodedBody)
        .timeout(_timeout);
    if (response.statusCode == 401 && auth && await refreshAccessToken()) {
      response = await http
          .patch(url, headers: await _headers(auth: auth), body: encodedBody)
          .timeout(_timeout);
    }
    return response;
  }

  static Future<http.Response> delete(String path, {bool auth = true}) async {
    final url = Uri.parse('${ApiConfig.baseUrl}$path');
    var response = await http
        .delete(url, headers: await _headers(auth: auth))
        .timeout(_timeout);
    if (response.statusCode == 401 && auth && await refreshAccessToken()) {
      response = await http
          .delete(url, headers: await _headers(auth: auth))
          .timeout(_timeout);
    }
    return response;
  }

  /// GET an external URL (e.g. Google Maps) without auth headers.
  static Future<http.Response> getExternal(Uri url) =>
      http.get(url).timeout(_timeout);
}
