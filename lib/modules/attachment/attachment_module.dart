/// 模块：attachment
/// 职责：attachment 模块装配入口。
/// 约束：只注册 AttachmentPort。
library;

import 'dart:io';

import '../../core/database/app_database.dart';
import '../../core/database/database_factory_setup.dart';
import '../../core/di/port_registry.dart';
import '../../core/remote/remote_server.dart';
import 'data/dao/attachment_dao.dart';
import 'data/port/attachment_port_impl.dart';
import 'data/storage/attachment_storage.dart';
import 'data/storage/remote_attachment_storage.dart';
import 'domain/ports/attachment_port.dart';

class AttachmentModule {
  static void register(AppDatabase db) {
    final dao = AttachmentDao(db.raw);

    // 本地存储始终创建：桌面端用它读写文件，
    // 并把它挂到远程服务上，手机才能下载/上传照片。
    final local = AttachmentStorage();

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      RemoteServer.instance.setBlobStore(
        read: local.read,
        write: local.write,
      );
    }

    // 手机端处于远程模式时，附件也走 PC，避免文件落到手机本地造成数据割裂。
    final client = RemoteRuntime.client;
    final AttachmentStorage storage =
        RemoteRuntime.active && client != null
            ? RemoteAttachmentStorage(client)
            : local;

    PortRegistry.instance
        .register<AttachmentPort>(AttachmentPortImpl(dao, storage));
  }
}
