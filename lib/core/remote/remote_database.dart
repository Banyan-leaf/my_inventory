/// 模块：core / remote
/// 职责：把 sqflite 的 Database 接口代理到 PC 端，实现「手机操作、电脑存数据」。
/// 依赖：sqflite_common、remote_client。
/// 约束：
///   1. 只做 SQL 转发与结果还原，业务规则仍在各 DAO / Port 中。
///   2. 事务采用「先排队、提交时一次性发送」的方式，由服务端原子执行。
///   3. 事务内暂不支持「读到未提交的写」（本项目的三处事务都是纯写，
///      见 backup_port_impl / location_dao / candidate_dao）。
library;

import 'dart:typed_data';

import 'package:sqflite_common/sqlite_api.dart';

import 'remote_client.dart';

/// 远程数据库工厂。
///
/// 用法：在 [setupDatabaseFactory] 中替换全局 databaseFactory，
/// 之后所有 `openDatabase(...)` 都会得到 [RemoteDatabase]。
class RemoteDatabaseFactory implements DatabaseFactory {
  RemoteDatabaseFactory(this.client);

  /// 底层 HTTP 客户端。
  final RemoteClient client;

  /// 打开「远程数据库」。
  ///
  /// 本地的 [path]、onCreate、onUpgrade 全部忽略：表结构由 PC 端负责，
  /// 这里只确认服务可达后返回代理对象。
  @override
  Future<Database> openDatabase(String path, {OpenDatabaseOptions? options}) async {
    await client.ping();
    return RemoteDatabase(client, path);
  }

  @override
  Future<String> getDatabasesPath() async => '/remote';

  @override
  Future<void> setDatabasesPath(String path) async {}

  @override
  Future<void> deleteDatabase(String path) async {}

  @override
  Future<bool> databaseExists(String path) async => true;

  @override
  Future<void> writeDatabaseBytes(String path, Uint8List bytes) =>
      throw UnsupportedError('远程模式不支持写数据库文件');

  @override
  Future<Uint8List> readDatabaseBytes(String path) =>
      throw UnsupportedError('远程模式不支持读数据库文件');
}

/// 单条待发送的 SQL。
class _Stmt {
  _Stmt(this.method, this.sql, this.args);

  final String method;
  final String sql;
  final List<Object?>? args;

  Map<String, Object?> toJson() => {
        'method': method,
        'sql': sql,
        'args': args,
      };
}

/// 远程数据库。
class RemoteDatabase implements Database {
  RemoteDatabase(this._client, this._path);

  final RemoteClient _client;
  final String _path;
  bool _open = true;

  @override
  String get path => _path;

  @override
  bool get isOpen => _open;

  @override
  Database get database => this;

  @override
  Future<void> close() async {
    _open = false;
    _client.dispose();
  }

  // ============ 基础执行 ============

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    await _client.db('execute', sql: sql, args: arguments);
  }

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) async {
    final res = await _client.db('insert', sql: sql, args: arguments);
    return (res['id'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) async {
    final res = await _client.db('update', sql: sql, args: arguments);
    return (res['changes'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<int> rawDelete(String sql, [List<Object?>? arguments]) async {
    final res = await _client.db('delete', sql: sql, args: arguments);
    return (res['changes'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    final res = await _client.db('query', sql: sql, args: arguments);
    return RemoteClient.decodeRows(res['rows']);
  }

  @override
  Future<QueryCursor> rawQueryCursor(
    String sql,
    List<Object?>? arguments, {
    int? bufferSize,
  }) =>
      throw UnsupportedError('远程模式暂不支持游标查询');

  // ============ 便捷方法 ============

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    return rawInsert(
      _buildInsert(table, values, nullColumnHack, conflictAlgorithm),
      values.isEmpty ? null : values.values.toList(),
    );
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    return rawQuery(
      _buildQuery(
        table,
        distinct: distinct,
        columns: columns,
        where: where,
        groupBy: groupBy,
        having: having,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      ),
      whereArgs,
    );
  }

  @override
  Future<QueryCursor> queryCursor(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
    int? bufferSize,
  }) =>
      throw UnsupportedError('远程模式暂不支持游标查询');

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    final sql = _buildUpdate(table, values, where, conflictAlgorithm);
    return rawUpdate(sql, [...values.values, ...?whereArgs]);
  }

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) {
    final sql = 'DELETE FROM $table${_where(where)}';
    return rawDelete(sql, whereArgs);
  }

  @override
  Batch batch() => _RemoteBatch(this);

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    final txn = _RemoteTransaction(this);
    final result = await action(txn);
    await txn._flush();
    return result;
  }

  @override
  Future<T> readTransaction<T>(Future<T> Function(Transaction txn) action) =>
      transaction(action);

  @override
  Future<T> devInvokeMethod<T>(String method, [Object? arguments]) =>
      throw UnsupportedError('远程模式不支持 devInvokeMethod');

  @override
  Future<T> devInvokeSqlMethod<T>(
    String method,
    String sql, [
    List<Object?>? arguments,
  ]) =>
      throw UnsupportedError('远程模式不支持 devInvokeSqlMethod');
}

/// 批量操作：收集后一次发送。
class _RemoteBatch implements Batch {
  _RemoteBatch(this._db);

  /// 所属数据库（用于发送）。
  final RemoteDatabase _db;

  /// 收集到的语句。事务内的 batch 会直接并入事务队列。
  final List<_Stmt> _stmts = [];

  @override
  int get length => _stmts.length;

  void _add(String method, String sql, List<Object?>? args) {
    _stmts.add(_Stmt(method, sql, args));
  }

  @override
  void rawInsert(String sql, [List<Object?>? arguments]) =>
      _add('insert', sql, arguments);

  @override
  void insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    _add(
      'insert',
      _buildInsert(table, values, nullColumnHack, conflictAlgorithm),
      values.isEmpty ? null : values.values.toList(),
    );
  }

  @override
  void rawUpdate(String sql, [List<Object?>? arguments]) =>
      _add('update', sql, arguments);

  @override
  void update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    _add(
      'update',
      _buildUpdate(table, values, where, conflictAlgorithm),
      [...values.values, ...?whereArgs],
    );
  }

  @override
  void rawDelete(String sql, [List<Object?>? arguments]) =>
      _add('delete', sql, arguments);

  @override
  void delete(String table, {String? where, List<Object?>? whereArgs}) {
    _add('delete', 'DELETE FROM $table${_where(where)}', whereArgs);
  }

  @override
  void execute(String sql, [List<Object?>? arguments]) =>
      _add('execute', sql, arguments);

  @override
  void rawQuery(String sql, [List<Object?>? arguments]) =>
      _add('query', sql, arguments);

  @override
  void query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    _add(
      'query',
      _buildQuery(
        table,
        distinct: distinct,
        columns: columns,
        where: where,
        groupBy: groupBy,
        having: having,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      ),
      whereArgs,
    );
  }

  @override
  Future<List<Object?>> commit({
    bool? exclusive,
    bool? noResult,
    bool? continueOnError,
  }) =>
      _send(noResult: noResult, continueOnError: continueOnError);

  @override
  Future<List<Object?>> apply({bool? noResult, bool? continueOnError}) =>
      _send(noResult: noResult, continueOnError: continueOnError);

  Future<List<Object?>> _send({bool? noResult, bool? continueOnError}) async {
    if (_stmts.isEmpty) return const <Object?>[];
    final res = await _db._client.db(
      'batch',
      statements: _stmts.map((s) => s.toJson()).toList(),
    );
    if (noResult == true) return const <Object?>[];
    final raw = res['results'];
    if (raw is! List) return const <Object?>[];
    return raw;
  }
}

/// 远程事务：写操作先排队，提交时一次性发送，由服务端原子执行。
class _RemoteTransaction implements Transaction {
  _RemoteTransaction(this._db);

  final RemoteDatabase _db;

  /// 待提交的写操作。
  final List<_Stmt> _queue = [];

  /// 提交队列。空队列直接返回。
  Future<void> _flush() async {
    if (_queue.isEmpty) return;
    await _db._client.db(
      'batch',
      statements: _queue.map((s) => s.toJson()).toList(),
    );
  }

  @override
  Database get database => _db;

  // ---- 写操作：排队 ----
  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) async {
    _queue.add(_Stmt('execute', sql, arguments));
  }

  @override
  Future<int> rawInsert(String sql, [List<Object?>? arguments]) async {
    _queue.add(_Stmt('insert', sql, arguments));
    // 尚未提交，拿不到真实 id；本项目事务内的插入都没有使用返回值。
    return 0;
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    _queue.add(
      _Stmt(
        'insert',
        _buildInsert(table, values, nullColumnHack, conflictAlgorithm),
        values.isEmpty ? null : values.values.toList(),
      ),
    );
    return 0;
  }

  @override
  Future<int> rawUpdate(String sql, [List<Object?>? arguments]) async {
    _queue.add(_Stmt('update', sql, arguments));
    return 0;
  }

  @override
  Future<int> update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    _queue.add(_Stmt(
      'update',
      _buildUpdate(table, values, where, conflictAlgorithm),
      [...values.values, ...?whereArgs],
    ));
    return 0;
  }

  @override
  Future<int> rawDelete(String sql, [List<Object?>? arguments]) async {
    _queue.add(_Stmt('delete', sql, arguments));
    return 0;
  }

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) async {
    _queue.add(_Stmt('delete', 'DELETE FROM $table${_where(where)}', whereArgs));
    return 0;
  }

  // ---- 读操作：直接走服务端（不保证读到未提交的写）----
  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) =>
      _db.rawQuery(sql, arguments);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) =>
      _db.query(
        table,
        distinct: distinct,
        columns: columns,
        where: where,
        whereArgs: whereArgs,
        groupBy: groupBy,
        having: having,
        orderBy: orderBy,
        limit: limit,
        offset: offset,
      );

  @override
  Future<QueryCursor> rawQueryCursor(
    String sql,
    List<Object?>? arguments, {
    int? bufferSize,
  }) =>
      throw UnsupportedError('远程模式暂不支持游标查询');

  @override
  Future<QueryCursor> queryCursor(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
    int? bufferSize,
  }) =>
      throw UnsupportedError('远程模式暂不支持游标查询');

  @override
  Batch batch() => _TxnBatch(this);
}

/// 事务内的 batch：commit 时并入事务队列，真正发送交给事务提交。
class _TxnBatch implements Batch {
  _TxnBatch(this._txn);

  final _RemoteTransaction _txn;
  final List<_Stmt> _stmts = [];

  @override
  int get length => _stmts.length;

  void _add(String method, String sql, List<Object?>? args) =>
      _stmts.add(_Stmt(method, sql, args));

  @override
  void rawInsert(String sql, [List<Object?>? arguments]) =>
      _add('insert', sql, arguments);

  @override
  void insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _add(
        'insert',
        _buildInsert(table, values, nullColumnHack, conflictAlgorithm),
        values.isEmpty ? null : values.values.toList(),
      );

  @override
  void rawUpdate(String sql, [List<Object?>? arguments]) =>
      _add('update', sql, arguments);

  @override
  void update(
    String table,
    Map<String, Object?> values, {
    String? where,
    List<Object?>? whereArgs,
    ConflictAlgorithm? conflictAlgorithm,
  }) =>
      _add(
        'update',
        _buildUpdate(table, values, where, conflictAlgorithm),
        [...values.values, ...?whereArgs],
      );

  @override
  void rawDelete(String sql, [List<Object?>? arguments]) =>
      _add('delete', sql, arguments);

  @override
  void delete(String table, {String? where, List<Object?>? whereArgs}) =>
      _add('delete', 'DELETE FROM $table${_where(where)}', whereArgs);

  @override
  void execute(String sql, [List<Object?>? arguments]) =>
      _add('execute', sql, arguments);

  @override
  void rawQuery(String sql, [List<Object?>? arguments]) =>
      _add('query', sql, arguments);

  @override
  void query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) =>
      _add(
        'query',
        _buildQuery(
          table,
          distinct: distinct,
          columns: columns,
          where: where,
          groupBy: groupBy,
          having: having,
          orderBy: orderBy,
          limit: limit,
          offset: offset,
        ),
        whereArgs,
      );

  @override
  Future<List<Object?>> commit({
    bool? exclusive,
    bool? noResult,
    bool? continueOnError,
  }) async {
    _txn._queue.addAll(_stmts);
    return const <Object?>[];
  }

  @override
  Future<List<Object?>> apply({bool? noResult, bool? continueOnError}) =>
      commit(noResult: noResult, continueOnError: continueOnError);
}

// ============ SQL 构造（与 sqflite 内部逻辑保持一致）============

String _where(String? where) => where == null ? '' : ' WHERE $where';

String _buildInsert(
  String table,
  Map<String, Object?> values,
  String? nullColumnHack,
  ConflictAlgorithm? conflictAlgorithm,
) {
  final sb = StringBuffer('INSERT ');
  if (conflictAlgorithm != null) {
    sb.write('OR ${conflictAlgorithm.name.toUpperCase()} ');
  }
  sb.write('INTO $table ');
  if (values.isEmpty) {
    sb.write('(${nullColumnHack ?? 'NULL'}) VALUES (NULL)');
  } else {
    sb.write('(${values.keys.join(', ')}) VALUES (${List.filled(values.length, '?').join(', ')})');
  }
  return sb.toString();
}

String _buildUpdate(
  String table,
  Map<String, Object?> values,
  String? where,
  ConflictAlgorithm? conflictAlgorithm,
) {
  final sb = StringBuffer('UPDATE ');
  if (conflictAlgorithm != null) {
    sb.write('OR ${conflictAlgorithm.name.toUpperCase()} ');
  }
  sb.write('$table SET ');
  sb.write(values.keys.map((k) => '$k = ?').join(', '));
  sb.write(_where(where));
  return sb.toString();
}

String _buildQuery(
  String table, {
  bool? distinct,
  List<String>? columns,
  String? where,
  String? groupBy,
  String? having,
  String? orderBy,
  int? limit,
  int? offset,
}) {
  final sb = StringBuffer('SELECT ');
  if (distinct == true) sb.write('DISTINCT ');
  sb.write(columns == null || columns.isEmpty ? '*' : columns.join(', '));
  sb.write(' FROM $table');
  sb.write(_where(where));
  if (groupBy != null) sb.write(' GROUP BY $groupBy');
  if (having != null) sb.write(' HAVING $having');
  if (orderBy != null) sb.write(' ORDER BY $orderBy');
  if (limit != null) sb.write(' LIMIT $limit');
  if (offset != null) {
    if (limit == null) sb.write(' LIMIT -1');
    sb.write(' OFFSET $offset');
  }
  return sb.toString();
}
