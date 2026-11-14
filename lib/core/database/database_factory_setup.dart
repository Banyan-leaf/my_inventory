/// 模块：core / database
/// 职责：根据运行平台初始化 sqflite 的 databaseFactory。
/// 依赖：sqflite、sqflite_common_ffi、dart:io、远程配置。
/// 约束：
///   1. 所有平台差异集中在此文件，其他模块不感知平台。
///   2. 必须在 AppDatabase.open() 之前调用。
///   3. 手机端若配置了远程地址，则使用远程数据库；连不上时回退本地库，
///      并把失败原因记录到 [RemoteRuntime]，供设置页展示。
library;

import 'dart:io';

import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_database.dart';
import '../remote/remote_client.dart';
import '../remote/remote_config.dart';
import '../remote/remote_database.dart';
import '../utils/app_logger.dart';

/// 远程模式运行时状态，供设置页读取。
class RemoteRuntime {
  RemoteRuntime._();

  /// 本次启动是否成功进入了远程模式。
  static bool active = false;

  /// 最近一次连接失败的原因（为空表示没失败）。
  static String? lastError;

  /// 远程模式下的 HTTP 客户端，供附件等模块复用。
  static RemoteClient? client;
}

/// 初始化数据库工厂。
///
/// 平台规则：
///   - Windows / Linux / macOS 桌面：使用 sqflite_common_ffi（本地库）
///   - Android / iOS：默认本地库；若配置了远程地址则走远程库
///   - Web：当前阶段不支持，直接抛错
///
/// 幂等：多次调用无副作用。
Future<void> setupDatabaseFactory() async {
  RemotePlatformFlags.isMobile = Platform.isAndroid || Platform.isIOS;

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    sqflite.databaseFactory = databaseFactoryFfi;
    return;
  }

  if (Platform.isAndroid || Platform.isIOS) {
    final cfg = await RemoteConfig.load();
    if (!cfg.isUsable) return;

    final client = RemoteClient(baseUrl: cfg.baseUrl, token: cfg.token);
    try {
      await client.ping();
      // 不能写全局 databaseFactory（sqflite 只认内部实现），改为覆盖 open()。
      AppDatabase.factoryOverride = RemoteDatabaseFactory(client);
      RemoteRuntime.active = true;
      RemoteRuntime.client = client;
      RemoteRuntime.lastError = null;
      AppLogger.info('DatabaseFactory', '已启用远程模式: ${cfg.baseUrl}');
    } catch (e) {
      client.dispose();
      RemoteRuntime.active = false;
      RemoteRuntime.client = null;
      RemoteRuntime.lastError = e.toString();
      AppLogger.warn('DatabaseFactory', '远程服务不可达，回退本地数据库: $e');
    }
  }
}
