/// 模块：core / remote
/// 职责：手机端访问 PC 服务的 HTTP 客户端。
/// 依赖：dart:io、dart:convert。
/// 约束：
///   1. 不引入额外 http 包，直接用 HttpClient，减少依赖。
///   2. 所有错误统一抛 [RemoteException]，带可读中文消息，便于设置页展示。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// 远程访问异常。
class RemoteException implements Exception {
  const RemoteException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 远程客户端。
///
/// 一个实例复用一个 HttpClient，减少握手开销。
class RemoteClient {
  RemoteClient({required this.baseUrl, required this.token}) {
    _http.connectionTimeout = const Duration(seconds: 6);
    _http.idleTimeout = const Duration(seconds: 15);
  }

  /// 形如 `http://192.168.1.10:8787`。
  final String baseUrl;

  /// 访问令牌。
  final String token;

  final HttpClient _http = HttpClient();

  /// 探测服务是否可用。
  ///
  /// 成功返回服务端信息；失败抛 [RemoteException]。
  Future<Map<String, dynamic>> ping() async {
    try {
      final res = await _send('GET', '/ping', null);
      return res;
    } on RemoteException {
      rethrow;
    } catch (e) {
      throw RemoteException('无法连接 $baseUrl：$e');
    }
  }

  /// 调用数据库接口。
  Future<Map<String, dynamic>> db(
    String op, {
    String? sql,
    List<Object?>? args,
    List<Map<String, Object?>>? statements,
  }) async {
    final body = <String, dynamic>{'op': op};
    if (sql != null) body['sql'] = sql;
    if (args != null) body['args'] = args;
    if (statements != null) body['statements'] = statements;
    return _send('POST', '/api/db', body);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path,
    Map<String, dynamic>? body,
  ) async {
    final uri = Uri.parse('$baseUrl$path');
    HttpClientRequest req;
    try {
      req = await _http.openUrl(method, uri);
    } catch (e) {
      throw RemoteException('无法连接 $baseUrl：$e');
    }

    req.headers.set('x-token', token);
    if (body != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(body));
    }

    HttpClientResponse res;
    try {
      res = await req.close().timeout(const Duration(seconds: 20));
    } on SocketException catch (e) {
      throw RemoteException('网络不可达：${e.message}');
    } on TimeoutException catch (_) {
      throw const RemoteException('连接超时，请检查地址、端口和网络');
    }

    final text = await utf8.decoder.bind(res).join();

    Map<String, dynamic>? decoded;
    if (text.isNotEmpty) {
      try {
        final v = jsonDecode(text);
        if (v is Map) decoded = v.cast<String, dynamic>();
      } catch (_) {
        // 非 JSON 响应，下面按状态码报错。
      }
    }

    if (res.statusCode == 401) {
      throw const RemoteException('令牌不正确，请检查 PC 端显示的令牌');
    }

    if (res.statusCode >= 400 || decoded == null) {
      final msg = decoded?['error']?.toString() ?? 'HTTP ${res.statusCode}';
      throw RemoteException(msg);
    }

    if (decoded['ok'] == false) {
      throw RemoteException(decoded['error']?.toString() ?? '服务端返回失败');
    }

    return decoded;
  }

  /// 读取附件字节。服务端没有该文件时返回 null。
  Future<Uint8List?> getBlob(String name) async {
    final uri = Uri.parse('$baseUrl/api/blob')
        .replace(queryParameters: {'name': name});
    final req = await _open('GET', uri);
    final res = await _close(req, const Duration(seconds: 20));
    if (res.statusCode == 404) {
      await res.drain<void>();
      return null;
    }
    if (res.statusCode == 401) {
      await res.drain<void>();
      throw const RemoteException('令牌不正确，请检查 PC 端显示的令牌');
    }
    if (res.statusCode >= 400) {
      await res.drain<void>();
      throw RemoteException('读取附件失败：HTTP ${res.statusCode}');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in res) {
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  /// 上传附件字节，返回服务端生成的文件名。
  Future<String> putBlob(Uint8List bytes, String extension) async {
    final uri = Uri.parse('$baseUrl/api/blob')
        .replace(queryParameters: {'ext': extension});
    final req = await _open('POST', uri);
    req.headers.contentType = ContentType.binary;
    req.add(bytes);
    final res = await _close(req, const Duration(seconds: 30));
    final text = await utf8.decoder.bind(res).join();
    final decoded = jsonDecode(text);
    if (res.statusCode >= 400 || decoded is! Map || decoded['ok'] != true) {
      throw RemoteException(
        decoded is Map ? '${decoded['error'] ?? '上传失败'}' : '上传失败：HTTP ${res.statusCode}',
      );
    }
    return decoded['name'] as String;
  }

  Future<HttpClientRequest> _open(String method, Uri uri) async {
    try {
      final req = await _http.openUrl(method, uri);
      req.headers.set('x-token', token);
      return req;
    } on SocketException catch (e) {
      throw RemoteException('网络不可达：${e.message}');
    }
  }

  Future<HttpClientResponse> _close(
    HttpClientRequest req,
    Duration timeout,
  ) async {
    try {
      return await req.close().timeout(timeout);
    } on SocketException catch (e) {
      throw RemoteException('网络不可达：${e.message}');
    } on TimeoutException catch (_) {
      throw const RemoteException('连接超时，请检查地址、端口和网络');
    }
  }

  /// 释放连接池。
  void dispose() => _http.close(force: true);

  /// 把服务端返回的行还原成普通值（BLOB 走 base64）。
  static List<Map<String, Object?>> decodeRows(Object? raw) {
    if (raw is! List) return const <Map<String, Object?>>[];
    return raw.whereType<Map>().map((row) {
      return row.map((k, v) => MapEntry(k.toString(), _decodeValue(v)));
    }).toList();
  }

  static Object? _decodeValue(Object? v) {
    if (v is Map && v.containsKey('__bytes__')) {
      return base64Decode(v['__bytes__'] as String);
    }
    if (v is Uint8List) return v;
    return v;
  }
}
