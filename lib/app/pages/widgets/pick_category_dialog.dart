/// 模块：app / pages / widgets
/// 职责：从分类列表中选择一个分类（或"未分类"）。
/// 约束：
///   1. 返回分类 id；"未分类"返回 [kCategoryUnclassified]，取消返回
///      [kCategoryPickCancelled]。
///   2. 分类支持父子层级，用"父 / 子"路径展示，避免同名歧义。
library;

import 'package:flutter/material.dart';

import '../../../core/di/port_registry.dart';
import '../../../modules/category/domain/entities/category.dart';
import '../../../modules/category/domain/ports/category_port.dart';

/// 用户取消的返回值。
const int kCategoryPickCancelled = -999999;

/// "无分类 / 顶级"的返回值（真实分类 id 均为正整数）。
const int kCategoryNone = 0;

/// 语义别名：物品分类选择时 0 表示"未分类"。
const int kCategoryUnclassified = kCategoryNone;

/// 展示分类选择对话框。
///
/// [title] 标题文本。
///
/// [currentId] 当前分类，用于打勾：
///   - 传 [kCategoryNone] 表示选中"无分类 / 顶级"；
///   - 不传（null）表示当前分类未知（如批量修改多件物品），不显示勾选。
///
/// [noneLabel] / [noneIcon] 自定义第一项（物品为"未分类"，
/// 分类选父级时为"顶级分类"）。
/// [excludeIds] 从列表中排除的分类（如批量改父级时排除选中项及其后代）。
Future<int> showPickCategoryDialog(
  BuildContext context, {
  String title = '选择分类',
  int? currentId,
  String noneLabel = '未分类',
  IconData noneIcon = Icons.inbox_outlined,
  Set<int> excludeIds = const {},
}) async {
  final port = PortRegistry.instance.resolve<CategoryPort>();
  final list = await port.all();
  if (!context.mounted) return kCategoryPickCancelled;

  final byId = <int, Category>{
    for (final c in list)
      if (c.id != null) c.id!: c,
  };

  final result = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.65,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: Icon(noneIcon),
                    title: Text(noneLabel),
                    trailing: currentId == kCategoryNone
                        ? const Icon(Icons.check, color: Colors.teal)
                        : null,
                    onTap: () => Navigator.pop(ctx, kCategoryNone),
                  ),
                  for (final c in list.where(
                    (c) => c.id == null || !excludeIds.contains(c.id),
                  ))
                    ListTile(
                      leading: Icon(
                        c.parentId == null
                            ? Icons.folder_outlined
                            : Icons.subdirectory_arrow_right,
                      ),
                      title: Text(_categoryPath(c, byId)),
                      trailing: c.id == currentId
                          ? const Icon(Icons.check, color: Colors.teal)
                          : null,
                      onTap: () => Navigator.pop(ctx, c.id!),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    ),
  );
  return result ?? kCategoryPickCancelled;
}

/// 拼接分类路径：根分类 -> … -> 当前分类。
///
/// 层级异常（父级缺失/成环）时截断，最多向上 10 层。
String _categoryPath(Category c, Map<int, Category> byId) {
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
