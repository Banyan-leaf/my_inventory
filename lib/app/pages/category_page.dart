/// 模块：app / pages / category
/// 职责：分类管理页。
/// 功能：树形列表、新增、编辑（改名 / 改父分类）、多选批量改父级 / 删除。
/// 约束：
///   1. 分类支持 parent_id，本页按树形缩进展示，父级用完整路径标注。
///   2. 删除分类前先清空引用它的物品分类，避免物品变成"孤儿"后
///      在物品页不可见；子分类由 CategoryPort 上移一级。
///   3. 数据变更后调 AppRefresh.bump()。
library;

import 'package:flutter/material.dart';

import '../../core/di/port_registry.dart';
import '../../core/error/app_exception.dart';
import '../../core/refresh/app_refresh.dart';
import '../../modules/category/domain/entities/category.dart';
import '../../modules/category/domain/ports/category_port.dart';
import '../../modules/item/domain/ports/item_port.dart';
import 'widgets/pick_category_dialog.dart';

class CategoryPage extends StatefulWidget {
  const CategoryPage({super.key});

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  List<Category> _list = const [];
  bool _loading = true;
  bool _selecting = false;
  final Set<int> _selected = {};

  CategoryPort get _port => PortRegistry.instance.resolve<CategoryPort>();
  ItemPort get _itemPort => PortRegistry.instance.resolve<ItemPort>();

  @override
  void initState() {
    super.initState();
    AppRefresh.instance.addListener(_onRefresh);
    _load();
  }

  @override
  void dispose() {
    AppRefresh.instance.removeListener(_onRefresh);
    super.dispose();
  }

  void _onRefresh() {
    if (mounted) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await _port.all();
    if (!mounted) return;
    setState(() {
      _list = list;
      _loading = false;
      _selected.removeWhere((id) => !list.any((c) => c.id == id));
      if (_selected.isEmpty && _selecting) _selecting = false;
    });
  }

  // ---------- 树形结构 ----------

  /// 按父子关系展开成"根 → 子"的行列表，附带缩进层级。
  ///
  /// 父级缺失（历史脏数据）的分类按根处理；成环的分类兜底追加，
  /// 保证任何分类都能被看到、被选中。
  List<({Category category, int depth})> _rows() {
    final ids = _list.map((c) => c.id).whereType<int>().toSet();
    final children = <int?, List<Category>>{};
    for (final c in _list) {
      final parent =
          (c.parentId != null && ids.contains(c.parentId)) ? c.parentId : null;
      children.putIfAbsent(parent, () => []).add(c);
    }

    final rows = <({Category category, int depth})>[];
    final visited = <int>{};

    void walk(int? parentId, int depth) {
      for (final c in children[parentId] ?? const <Category>[]) {
        if (c.id != null && !visited.add(c.id!)) continue;
        rows.add((category: c, depth: depth));
        walk(c.id, depth + 1);
      }
    }

    walk(null, 0);

    // 兜底：因成环 / 父级异常而没走到的分类
    for (final c in _list) {
      if (c.id != null && !visited.contains(c.id)) {
        rows.add((category: c, depth: 0));
      }
    }
    return rows;
  }

  Map<int, Category> get _byId => {
        for (final c in _list)
          if (c.id != null) c.id!: c,
      };

  /// 完整路径："父 / 子 / 孙"。
  String _path(Category c) {
    final byId = _byId;
    final parts = <String>[c.name];
    var parentId = c.parentId;
    var guard = 0;
    while (parentId != null && guard < 10) {
      final parent = byId[parentId];
      if (parent == null) break;
      parts.insert(0, parent.name);
      parentId = parent.parentId;
      guard++;
    }
    return parts.join(' / ');
  }

  /// 某分类的所有后代 id（用于编辑 / 批量改父级时防环）。
  Set<int> _descendantIds(int id) {
    final children = <int, List<int>>{};
    for (final c in _list) {
      if (c.parentId != null && c.id != null) {
        children.putIfAbsent(c.parentId!, () => []).add(c.id!);
      }
    }
    final result = <int>{};
    void walk(int parentId) {
      for (final child in children[parentId] ?? const <int>[]) {
        if (result.add(child)) walk(child);
      }
    }

    walk(id);
    return result;
  }

  // ---------- 多选 ----------

  bool get _allSelected =>
      _list.isNotEmpty && _selected.length == _list.length;

  void _toggleSelecting() {
    setState(() {
      _selecting = !_selecting;
      if (!_selecting) _selected.clear();
    });
  }

  void _toggleSelect(int id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _selectAll() {
    setState(() {
      _selected
        ..clear()
        ..addAll(_list.map((c) => c.id).whereType<int>());
    });
  }

  void _clearSelection() {
    setState(() => _selected.clear());
  }

  // ---------- 单条 CRUD ----------

  Future<void> _add() async {
    final result = await _promptCategory(title: '新增分类');
    if (result == null || !mounted) return;
    try {
      await _port.create(Category(
        name: result.name,
        parentId: result.parentId,
      ));
      AppRefresh.instance.bump();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('创建失败：${e.message}')));
    }
  }

  Future<void> _edit(Category c) async {
    final result = await _promptCategory(title: '编辑分类', editing: c);
    if (result == null || !mounted) return;
    try {
      await _port.update(
        id: c.id!,
        name: result.name,
        parentId: result.parentId,
      );
      AppRefresh.instance.bump();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('保存失败：${e.message}')));
    }
  }

  Future<void> _delete(Category c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除分类'),
        content: Text(
          '确定删除"${c.name}"吗？\n'
          '物品会变成"未分类"，子分类会移到上一级。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _detachItems(c.id!);
      await _port.delete(c.id!);
      AppRefresh.instance.bump();
    } on AppException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('删除失败：${e.message}')));
    }
  }

  /// 把引用该分类的物品改为"未分类"。
  ///
  /// 物品页按 categoryId 分组渲染，分类 row 被删后若物品仍带着旧 id，
  /// 这些物品会从列表中"消失"，所以删除前必须先清空引用。
  Future<void> _detachItems(int categoryId) async {
    final items = await _itemPort.listBriefs(
      query: ItemQuery(categoryId: categoryId),
    );
    if (items.isEmpty) return;
    await _itemPort.bulkUpdateCategory(
      itemIds: items.map((e) => e.id).toList(),
      categoryId: null,
    );
  }

  /// 新增 / 编辑分类的对话框。返回名称和父级。
  ///
  /// [editing] 不为空时预填名称与父级，并在父级下拉中排除
  /// 自己及自己的后代，避免形成环。
  Future<({String name, int? parentId})?> _promptCategory({
    required String title,
    Category? editing,
  }) async {
    final ctrl = TextEditingController(text: editing?.name ?? '');
    int? parentId = editing?.parentId;

    final excluded = <int>{};
    if (editing?.id != null) {
      excluded.add(editing!.id!);
      excluded.addAll(_descendantIds(editing.id!));
    }

    return showDialog<({String name, int? parentId})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setStateDialog) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: '分类名称'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                initialValue: parentId,
                decoration: const InputDecoration(labelText: '父分类'),
                items: [
                  const DropdownMenuItem(
                    value: null,
                    child: Text('（无，顶级分类）'),
                  ),
                  for (final c in _list)
                    if (c.id != null && !excluded.contains(c.id))
                      DropdownMenuItem(
                        value: c.id,
                        child: Text(_path(c)),
                      ),
                ],
                onChanged: (v) => setStateDialog(() => parentId = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final name = ctrl.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(ctx, (name: name, parentId: parentId));
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- 批量操作 ----------

  Future<void> _bulkChangeParent() async {
    if (_selected.isEmpty) return;

    // 目标不能是选中项自己或其后代，否则会成环。
    final exclude = <int>{..._selected};
    for (final id in _selected) {
      exclude.addAll(_descendantIds(id));
    }

    final picked = await showPickCategoryDialog(
      context,
      title: '把 ${_selected.length} 个分类移到…',
      noneLabel: '顶级分类',
      noneIcon: Icons.vertical_align_top,
      excludeIds: exclude,
    );
    if (!mounted) return;
    if (picked == kCategoryPickCancelled) return;

    final parentId = picked == kCategoryNone ? null : picked;
    var success = 0;
    var fail = 0;
    for (final id in _selected) {
      try {
        await _port.changeParent(id: id, newParentId: parentId);
        success++;
      } catch (_) {
        fail++;
      }
    }
    if (!mounted) return;

    setState(() {
      _selected.clear();
      _selecting = false;
    });
    AppRefresh.instance.bump();

    final targetName =
        parentId == null ? '顶级分类' : (_byId[parentId]?.name ?? '分类 #$parentId');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          fail == 0
              ? '已移动 $success 个分类到「$targetName」'
              : '移动完成：$success 成功，$fail 失败',
        ),
      ),
    );
  }

  Future<void> _deleteSelected() async {
    if (_selected.isEmpty) return;
    final n = _selected.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('批量删除 $n 个分类'),
        content: Text(
          '确定删除选中的 $n 个分类吗？\n'
          '相关物品会变成"未分类"，子分类会移到上一级。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final ids = _selected.toList();
    var success = 0;
    var fail = 0;
    for (final id in ids) {
      try {
        await _detachItems(id);
        await _port.delete(id);
        success++;
      } catch (_) {
        fail++;
      }
    }
    if (!mounted) return;

    setState(() {
      _selected.clear();
      _selecting = false;
    });
    AppRefresh.instance.bump();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          fail == 0 ? '已删除 $success 个分类' : '删除完成：$success 成功，$fail 失败',
        ),
      ),
    );
  }

  // ---------- 界面 ----------

  AppBar _buildNormalAppBar() {
    return AppBar(
      title: const Text('分类管理'),
      actions: [
        IconButton(
          icon: const Icon(Icons.checklist),
          tooltip: '多选',
          onPressed: _list.isEmpty ? null : _toggleSelecting,
        ),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: '刷新',
          onPressed: _load,
        ),
      ],
    );
  }

  AppBar _buildSelectAppBar() {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: '退出多选',
        onPressed: _toggleSelecting,
      ),
      title: Text('已选 ${_selected.length}'),
    );
  }

  /// 多选时的底部操作栏：文字 + 图标，避免只靠图标猜功能。
  Widget _buildSelectBottomBar() {
    final enabled = _selected.isNotEmpty;
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.account_tree_outlined),
                  label: const Text('改父分类'),
                  onPressed: enabled ? _bulkChangeParent : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('删除'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                  ),
                  onPressed: enabled ? _deleteSelected : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectHeader() {
    return Material(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            Text('已选 ${_selected.length} / ${_list.length}'),
            const Spacer(),
            TextButton(
              onPressed: _allSelected ? _clearSelection : _selectAll,
              child: Text(_allSelected ? '取消全选' : '全选'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(({Category category, int depth}) row) {
    final c = row.category;
    final selected = _selected.contains(c.id);
    return ListTile(
      contentPadding: EdgeInsets.only(left: 16.0 + row.depth * 20, right: 8),
      leading: _selecting
          ? Checkbox(
              value: selected,
              onChanged: (_) => _toggleSelect(c.id!),
            )
          : Icon(
              c.parentId == null
                  ? Icons.folder_outlined
                  : Icons.subdirectory_arrow_right,
              color: c.parentId == null ? Colors.amber : Colors.grey,
            ),
      title: Text(c.name, overflow: TextOverflow.ellipsis),
      subtitle: row.depth == 0
          ? null
          : Text(
              _path(c),
              style: const TextStyle(fontSize: 11),
              overflow: TextOverflow.ellipsis,
            ),
      trailing: _selecting
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit, size: 18),
                  tooltip: '编辑',
                  onPressed: () => _edit(c),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  tooltip: '删除',
                  onPressed: () => _delete(c),
                ),
              ],
            ),
      onTap: _selecting ? () => _toggleSelect(c.id!) : () => _edit(c),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    return Scaffold(
      appBar: _selecting ? _buildSelectAppBar() : _buildNormalAppBar(),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _list.isEmpty
              ? const Center(
                  child: Text('暂无分类，点右下角 + 新建'),
                )
              : Column(
                  children: [
                    if (_selecting) _buildSelectHeader(),
                    Expanded(
                      child: ListView.separated(
                        itemCount: rows.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) => _buildRow(rows[i]),
                      ),
                    ),
                    if (_selecting) _buildSelectBottomBar(),
                  ],
                ),
      floatingActionButton: _selecting
          ? null
          : FloatingActionButton(
              onPressed: _add,
              tooltip: '新增分类',
              child: const Icon(Icons.add),
            ),
    );
  }
}
