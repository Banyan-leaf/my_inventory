/// 模块：core / remote
/// 职责：PC 端 HTTP 服务，把本地 SQLite 以受令牌保护的接口暴露给手机。
/// 依赖：dart:io、dart:convert、AppDatabase、RemoteConfig。
/// 约束：
///   1. 仅在桌面端启动；手机端调用 [start] 直接返回。
///   2. 所有 /api 接口必须携带与配置一致的 `x-token`，否则 401。
///   3. 只做转发，不在服务端写业务逻辑，业务规则仍由各 DAO / Port 保证。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';

import '../database/app_database.dart';
import '../utils/app_logger.dart';
import 'remote_config.dart';

/// PC 端远程服务。
///
/// 单例：与 App 同生命周期，重复 start 会先停掉旧实例。
class RemoteServer {
  RemoteServer._();

  /// 全局实例。
  static final RemoteServer instance = RemoteServer._();

  HttpServer? _http;
  Database? _db;

  /// 附件读回调，由 attachment 模块注入（core 不反向依赖模块）。
  Future<Uint8List?> Function(String name)? _blobRead;

  /// 附件写回调，返回生成的文件名。
  Future<String> Function(Uint8List bytes, String extension)? _blobWrite;
  String _token = '';
  int _port = RemoteConfig.defaultPort;

  /// 服务是否在运行。
  bool get isRunning => _http != null;

  /// 当前监听端口。
  int get port => _port;

  /// 当前令牌。
  String get token => _token;

  /// 注入附件读写能力。
  ///
  /// 由 attachment 模块在装配时调用，这样 core 不需要 import 模块。
  void setBlobStore({
    required Future<Uint8List?> Function(String name) read,
    required Future<String> Function(Uint8List bytes, String extension) write,
  }) {
    _blobRead = read;
    _blobWrite = write;
  }

  /// 按配置决定是否启动。
  ///
  /// 桌面端默认开启；手机端直接返回，避免 App 在手机上开服务。
  Future<void> startIfEnabled(AppDatabase db) async {
    if (!_isDesktop) return;
    final cfg = await RemoteConfig.load();
    if (!cfg.serverEnabled || cfg.token.isEmpty) {
      AppLogger.info('RemoteServer', '远程服务未开启，跳过启动');
      return;
    }
    await start(db: db.raw, port: cfg.port, token: cfg.token);
  }

  /// 启动服务。
  ///
  /// 绑定 0.0.0.0，允许同网段设备访问。
  Future<void> start({
    required Database db,
    required int port,
    required String token,
  }) async {
    await stop();
    _db = db;
    _token = token;
    try {
      final server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        port,
        shared: true,
      );
      _http = server;
      _port = port;
      server.listen(
        _handle,
        onError: (Object e) => AppLogger.error('RemoteServer', '监听出错', e, null),
      );
      AppLogger.info('RemoteServer', '远程服务已启动: 0.0.0.0:$port');
    } catch (e, st) {
      _http = null;
      AppLogger.error('RemoteServer', '启动失败（端口 $port 可能被占用）', e, st);
      rethrow;
    }
  }

  /// 停止服务。
  Future<void> stop() async {
    final server = _http;
    _http = null;
    if (server != null) {
      await server.close(force: true);
      AppLogger.info('RemoteServer', '远程服务已停止');
    }
  }

  // ============ 请求处理 ============

  Future<void> _handle(HttpRequest req) async {
    try {
      final path = req.uri.path;

      if (req.method == 'GET' && path == '/ping') {
        await _json(req.response, 200, {
          'ok': true,
          'app': 'my_inventory',
          'protocol': 1,
        });
        return;
      }

      if (path == '/api/blob') {
        if (!_authorized(req)) {
          await _json(req.response, 401, {'ok': false, 'error': '令牌无效'});
          return;
        }
        if (req.method == 'GET') {
          await _handleBlobGet(req);
          return;
        }
        if (req.method == 'POST') {
          await _handleBlobPut(req);
          return;
        }
      }

      if (req.method == 'POST' && path == '/api/db') {
        if (!_authorized(req)) {
          await _json(req.response, 401, {'ok': false, 'error': '令牌无效'});
          return;
        }
        final body = await _readJson(req);
        final result = await _dispatch(body);
        await _json(req.response, 200, result);
        return;
      }

      await _json(req.response, 404, {'ok': false, 'error': '未知接口'});
    } catch (e, st) {
      AppLogger.error('RemoteServer', '处理请求失败', e, st);
      try {
        await _json(req.response, 500, {
          'ok': false,
          'error': e.toString(),
        });
      } catch (_) {
        // 响应可能已发出，忽略。
      }
    }
  }

  Future<void> _handleBlobGet(HttpRequest req) async {
    final read = _blobRead;
    if (read == null) {
      await _json(req.response, 503, {'ok': false, 'error': '附件服务未就绪'});
      return;
    }
    final name = req.uri.queryParameters['name'] ?? '';
    if (name.isEmpty) {
      await _json(req.response, 400, {'ok': false, 'error': '缺少 name'});
      return;
    }
    final bytes = await read(name);
    if (bytes == null) {
      req.response.statusCode = 404;
      await req.response.close();
      return;
    }
    req.response.headers.contentType = ContentType.binary;
    req.response.add(bytes);
    await req.response.close();
  }

  Future<void> _handleBlobPut(HttpRequest req) async {
    final write = _blobWrite;
    if (write == null) {
      await _json(req.response, 503, {'ok': false, 'error': '附件服务未就绪'});
      return;
    }
    final ext = req.uri.queryParameters['ext'] ?? 'bin';
    final builder = BytesBuilder(copy: false);
    await for (final chunk in req) {
      builder.add(chunk);
    }
    final name = await write(builder.takeBytes(), ext);
    await _json(req.response, 200, {'ok': true, 'name': name});
  }

  bool _authorized(HttpRequest req) {
    final got = req.headers.value('x-token');
    return got != null && got == _token;
  }

  Future<Map<String, dynamic>> _readJson(HttpRequest req) async {
    final raw = await utf8.decoder.bind(req).join();
    if (raw.isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('请求体必须是 JSON 对象');
    }
    return decoded.cast<String, dynamic>();
  }

  Future<void> _json(
    HttpResponse res,
    int status,
    Map<String, dynamic> body,
  ) async {
    res.statusCode = status;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(body));
    await res.close();
  }

  /// 按 op 分派到数据库。
  Future<Map<String, dynamic>> _dispatch(Map<String, dynamic> body) async {
    final db = _db;
    if (db == null) {
      return {'ok': false, 'error': '数据库未就绪'};
    }

    final op = body['op'] as String?;
    final sql = body['sql'] as String?;
    final args = _args(body['args']);

    switch (op) {
      case 'query':
        _require(sql, op);
        final rows = await db.rawQuery(sql!, args);
        return {'ok': true, 'rows': rows.map(_encodeRow).toList()};

      case 'insert':
        _require(sql, op);
        final id = await db.rawInsert(sql!, args);
        return {'ok': true, 'id': id};

      case 'update':
        _require(sql, op);
        final n = await db.rawUpdate(sql!, args);
        return {'ok': true, 'changes': n};

      case 'delete':
        _require(sql, op);
        final n = await db.rawDelete(sql!, args);
        return {'ok': true, 'changes': n};

      case 'execute':
        _require(sql, op);
        await db.execute(sql!, args);
        return {'ok': true};

      case 'batch':
        final raw = body['statements'];
        if (raw is! List) {
          return {'ok': false, 'error': 'batch 缺少 statements'};
        }
        final results = await db.transaction((txn) async {
          final out = <Object?>[];
          for (final item in raw) {
            if (item is! Map) continue;
            final m = item['method'] as String?;
            final s = item['sql'] as String?;
            final a = _args(item['args']);
            if (s == null) continue;
            switch (m) {
              case 'insert':
                out.add(await txn.rawInsert(s, a));
                break;
              case 'update':
                out.add(await txn.rawUpdate(s, a));
                break;
              case 'delete':
                out.add(await txn.rawDelete(s, a));
                break;
              case 'query':
                out.add((await txn.rawQuery(s, a)).map(_encodeRow).toList());
                break;
              default:
                await txn.execute(s, a);
                out.add(null);
            }
          }
          return out;
        });
        return {'ok': true, 'results': results};

      default:
        return {'ok': false, 'error': '未知操作: $op'};
    }
  }

  void _require(String? sql, String? op) {
    if (sql == null || sql.isEmpty) {
      throw FormatException('操作 $op 缺少 sql');
    }
  }

  List<Object?> _args(Object? raw) {
    if (raw is List) return raw.cast<Object?>();
    return const <Object?>[];
  }

  Map<String, Object?> _encodeRow(Map<String, Object?> row) {
    return row.map((k, v) => MapEntry(k, _encodeValue(v)));
  }

  /// BLOB 走 base64，其余原样。
  ///
  /// 目前 schema 没有 BLOB 列，但先把协议定好，避免以后改协议。
  Object? _encodeValue(Object? v) {
    if (v is Uint8List) {
      return {'__bytes__': base64Encode(v)};
    }
    return v;
  }

  static bool get _isDesktop =>
      Platform.isWindows || Platform.isLinux || Platform.isMacOS;
}
