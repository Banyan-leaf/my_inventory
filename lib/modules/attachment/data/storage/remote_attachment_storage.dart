/// 模块：attachment / data / storage
/// 职责：远程模式下的附件存储，文件实际保存在 PC 上。
/// 依赖：AttachmentStorage、RemoteClient。
/// 约束：
///   1. 覆盖 [write]/[read]/[delete]，对上层完全透明。
///   2. 读取失败返回 null，由 UI 显示占位图，不抛异常打断页面。
library;

import 'dart:typed_data';

import '../../../../core/remote/remote_client.dart';
import 'attachment_storage.dart';

/// 把附件读写转发到 PC 端。
class RemoteAttachmentStorage extends AttachmentStorage {
  RemoteAttachmentStorage(this._client);

  final RemoteClient _client;

  /// 上传字节，返回服务端生成的文件名。
  @override
  Future<String> write(Uint8List bytes, String extension) {
    return _client.putBlob(bytes, extension);
  }

  /// 下载字节。远端没有或网络失败时返回 null。
  @override
  Future<Uint8List?> read(String filename) async {
    try {
      return await _client.getBlob(filename);
    } on RemoteException {
      return null;
    }
  }

  /// 远程模式暂不删除服务端文件。
  ///
  /// 删除附件时 DB 行会消失，文件成为孤儿；后续可加清理任务，
  /// 这里选择保留而不是静默删错文件。
  @override
  Future<void> delete(String filename) async {}
}
