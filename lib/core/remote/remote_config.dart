/// 模块：core / remote
/// 职责：远程访问配置的读写（地址、端口、令牌、开关）。
/// 依赖：shared_preferences、dart:math。
/// 约束：
///   1. 配置全部持久化到 shared_preferences，重启后仍有效。
///   2. 服务器地址不写死，由用户填写（校园网 / 局域网 / 穿透地址均可）。
///   3. 令牌首次使用时自动生成，用户可手动改成自己的。
library;

import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// 远程访问配置。
///
/// 同一份配置在 PC 与手机上有不同用途：
///   - PC（桌面端）：[serverEnabled] 控制是否启动 HTTP 服务，[port]/[token]
///     决定监听端口与访问口令。
///   - 手机（移动端）：[enabled] 控制是否以远程数据库启动，[host]/[port]/
///     [token] 用于连接 PC。
class RemoteConfig {
  const RemoteConfig({
    required this.serverEnabled,
    required this.enabled,
    required this.host,
    required this.port,
    required this.token,
  });

  /// 桌面端：是否启动远程服务。
  final bool serverEnabled;

  /// 移动端：是否使用远程数据库（需重启应用生效）。
  final bool enabled;

  /// 服务器地址。可填 IP、域名，甚至 Tailscale / 穿透后的域名。
  final String host;

  /// 服务器端口。
  final int port;

  /// 访问令牌，PC 与手机必须一致。
  final String token;

  /// 默认端口。
  static const int defaultPort = 8787;

  /// 手机端配置是否完整到可以尝试连接。
  bool get isUsable =>
      enabled && host.trim().isNotEmpty && port > 0 && port < 65536 && token.trim().isNotEmpty;

  /// 拼出 http 基地址。
  String get baseUrl => 'http://${host.trim()}:$port';

  // ============ 持久化 key ============
  static const String _kServerEnabled = 'remote_server_enabled';
  static const String _kEnabled = 'remote_client_enabled';
  static const String _kHost = 'remote_host';
  static const String _kPort = 'remote_port';
  static const String _kToken = 'remote_token';

  /// 默认配置（首次安装时使用）。
  static const RemoteConfig initial = RemoteConfig(
    serverEnabled: false,
    enabled: false,
    host: '',
    port: defaultPort,
    token: '',
  );

  /// 读取配置。首次调用会补齐令牌等默认值。
  static Future<RemoteConfig> load() async {
    final prefs = await SharedPreferences.getInstance();

    var token = prefs.getString(_kToken) ?? '';
    if (token.isEmpty) {
      token = generateToken();
      await prefs.setString(_kToken, token);
    }

    return RemoteConfig(
      // 默认关闭：不在用户无感知的情况下把数据暴露到网络上。
      serverEnabled: prefs.getBool(_kServerEnabled) ?? false,
      enabled: prefs.getBool(_kEnabled) ?? false,
      host: prefs.getString(_kHost) ?? '',
      port: prefs.getInt(_kPort) ?? defaultPort,
      token: token,
    );
  }

  /// 保存配置。
  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kServerEnabled, serverEnabled);
    await prefs.setBool(_kEnabled, enabled);
    await prefs.setString(_kHost, host);
    await prefs.setInt(_kPort, port);
    await prefs.setString(_kToken, token);
  }

  /// 复制一份并覆盖部分字段。
  RemoteConfig copyWith({
    bool? serverEnabled,
    bool? enabled,
    String? host,
    int? port,
    String? token,
  }) {
    return RemoteConfig(
      serverEnabled: serverEnabled ?? this.serverEnabled,
      enabled: enabled ?? this.enabled,
      host: host ?? this.host,
      port: port ?? this.port,
      token: token ?? this.token,
    );
  }

  /// 生成 32 位十六进制随机令牌。
  ///
  /// 使用 [Random.secure] 而不是普通 Random，避免令牌可预测。
  static String generateToken() {
    final rnd = Random.secure();
    final bytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

}

/// 平台标记，由 startup 代码写入，供无法 import dart:io 的场合使用。
class RemotePlatformFlags {
  RemotePlatformFlags._();

  /// 是否为 Android / iOS。
  static bool isMobile = false;
}
