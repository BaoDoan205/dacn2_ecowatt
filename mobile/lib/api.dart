import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class Api {
  Api()
    : http = Dio(
        BaseOptions(
          baseUrl: const String.fromEnvironment(
            'API_BASE_URL',
            defaultValue: 'http://127.0.0.1:8012/api/v1/',
          ).replaceFirst(RegExp(r'/?$'), '/'),
          connectTimeout: const Duration(seconds: 5),
          receiveTimeout: const Duration(seconds: 8),
        ),
      );

  final Dio http;
  final storage = const FlutterSecureStorage();
  static const tokenKey = 'ecowatt_session';
  String? _token;

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? data,
  }) async {
    final response = await http.request<dynamic>(
      path,
      data: data,
      options: Options(
        method: method,
        headers: {if (_token != null) 'Authorization': 'Bearer $_token'},
      ),
    );
    return response.data;
  }

  Future<Map<String, dynamic>?> restore() async {
    _token = await storage.read(key: tokenKey);
    if (_token == null) return null;
    try {
      return await request('auth/me') as Map<String, dynamic>;
    } on DioException catch (error) {
      if (error.response?.statusCode != 401) rethrow;
      await _clearRevokedSession();
      return null;
    }
  }

  Future<Map<String, dynamic>> recognizeAppliance(Uint8List photo) async {
    final response = await http.post<Map<String, dynamic>>(
      'ai/recognize-appliance',
      data: Stream<List<int>>.value(photo),
      options: Options(
        contentType: 'application/octet-stream',
        headers: {
          Headers.contentLengthHeader: photo.length,
          if (_token != null) 'Authorization': 'Bearer $_token',
        },
      ),
    );
    return response.data!;
  }

  Future<Map<String, dynamic>> signIn(
    String email,
    String password, {
    bool remember = true,
  }) async {
    final result =
        await request(
              'auth/login',
              method: 'POST',
              data: {'email': email, 'password': password},
            )
            as Map<String, dynamic>;
    final token = result['access_token'] as String;
    if (remember) {
      await storage.write(key: tokenKey, value: token);
    } else {
      await storage.delete(key: tokenKey);
    }
    _token = token;
    return result['user'] as Map<String, dynamic>;
  }

  Future<void> signOut() async {
    try {
      await http.post<void>(
        'auth/logout',
        options: Options(
          responseType: ResponseType.plain,
          headers: {if (_token != null) 'Authorization': 'Bearer $_token'},
        ),
      );
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (kDebugMode) {
        debugPrint('EcoWatt logout: ${error.type.name}, HTTP ${status ?? '-'}');
      }
      if (status == null) {
        // Mất mạng: không thu hồi được phiên trên máy chủ, nhưng vẫn phải
        // cho người dùng đăng xuất khỏi thiết bị này.
        if (kDebugMode) {
          debugPrint('EcoWatt logout: xoá phiên cục bộ khi ngoại tuyến');
        }
      } else if (status != 401) {
        // A lost or failed response can arrive after the server revoked the token.
        if (!await _serverEndedSession()) rethrow;
      }
    }
    await _clearRevokedSession();
  }

  Future<void> changePassword(String current, String next) async {
    await request(
      'auth/change-password',
      method: 'POST',
      data: {'current_password': current, 'new_password': next},
    );
    await _clearRevokedSession();
  }

  Future<bool> _serverEndedSession() async {
    try {
      await request('auth/me');
      return false;
    } on DioException catch (error) {
      return error.response?.statusCode == 401;
    }
  }

  Future<void> _clearRevokedSession() async {
    _token = null;
    try {
      await storage.delete(key: tokenKey);
    } on Exception catch (error) {
      // The server no longer accepts this token. Restore can retry deletion.
      if (kDebugMode) {
        debugPrint('EcoWatt session cleanup: ${error.runtimeType}');
      }
    }
  }

  Future<void> clear() async {
    await storage.delete(key: tokenKey);
    _token = null;
  }
}

String errorMessage(Object? error) {
  if (error is DioException) {
    final body = error.response?.data;
    if (body is Map && body['detail'] is String) {
      return body['detail'] as String;
    }
    if (error.response == null) {
      return 'Không kết nối được máy chủ. Hãy thử lại.';
    }
  }
  return 'Có lỗi xảy ra. Hãy thử lại.';
}
