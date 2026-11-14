/// 模块：test / remote
/// 职责：验证「手机端远程数据库 → PC 端 HTTP 服务 → SQLite」整条链路。
/// 说明：用内存库 + 本机回环端口，不依赖真实设备和网络环境。
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:my_inventory/core/remote/remote_client.dart';
import 'package:my_inventory/core/remote/remote_database.dart';
import 'package:my_inventory/core/remote/remote_server.dart';

void main() {
  const token = 'test-token-123';
  const port = 18787;

  late Database serverDb;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    serverDb = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await serverDb.execute('''
      CREATE TABLE item (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        qty INTEGER
      )
    ''');
    await RemoteServer.instance.start(db: serverDb, port: port, token: token);
  });

  tearDown(() async {
    await RemoteServer.instance.stop();
    await serverDb.close();
  });

  test('远程增删改查与事务', () async {
    final client = RemoteClient(baseUrl: 'http://127.0.0.1:$port', token: token);
    final db = RemoteDatabase(client, '/remote');

    final id = await db.insert('item', {'name': '螺丝刀', 'qty': 3});
    expect(id, 1);

    final rows = await db.query('item', where: 'id = ?', whereArgs: [id]);
    expect(rows.single['name'], '螺丝刀');
    expect(rows.single['qty'], 3);

    final changed = await db.update(
      'item',
      {'qty': 5},
      where: 'id = ?',
      whereArgs: [id],
    );
    expect(changed, 1);

    // 事务：两条插入应一次性提交。
    await db.transaction((txn) async {
      await txn.insert('item', {'name': '扳手', 'qty': 1});
      await txn.insert('item', {'name': '钳子', 'qty': 2});
    });
    expect((await db.query('item')).length, 3);

    final deleted = await db.delete(
      'item',
      where: 'name = ?',
      whereArgs: ['钳子'],
    );
    expect(deleted, 1);
    expect((await db.query('item')).length, 2);

    await db.close();
  });

  test('令牌错误时拒绝访问', () async {
    final client = RemoteClient(
      baseUrl: 'http://127.0.0.1:$port',
      token: 'wrong-token',
    );
    await expectLater(
      client.db('query', sql: 'SELECT 1'),
      throwsA(isA<RemoteException>()),
    );
    client.dispose();
  });

  test('服务不可达时抛出可读错误', () async {
    final client = RemoteClient(
      baseUrl: 'http://127.0.0.1:18788',
      token: token,
    );
    await expectLater(client.ping(), throwsA(isA<RemoteException>()));
    client.dispose();
  });

  test('附件上传与下载', () async {
    final store = <String, List<int>>{};
    RemoteServer.instance.setBlobStore(
      read: (name) async =>
          store[name] == null ? null : Uint8List.fromList(store[name]!),
      write: (bytes, ext) async {
        final name = 'file_1.$ext';
        store[name] = bytes;
        return name;
      },
    );

    final client = RemoteClient(baseUrl: 'http://127.0.0.1:$port', token: token);
    final name = await client.putBlob(Uint8List.fromList([1, 2, 3]), 'jpg');
    expect(name, 'file_1.jpg');

    final got = await client.getBlob(name);
    expect(got, isNotNull);
    expect(got!.toList(), [1, 2, 3]);

    // 不存在的文件返回 null，而不是抛异常。
    expect(await client.getBlob('missing.jpg'), isNull);
    client.dispose();
  });
}
