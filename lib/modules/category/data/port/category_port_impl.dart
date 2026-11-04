/// 模块：category / data / port
/// 职责：CategoryPort 的实现，含父级合法性（存在性 / 防环）校验。
library;

import '../../../../core/error/app_exception.dart';
import '../../domain/entities/category.dart';
import '../../domain/ports/category_port.dart';
import '../../domain/ports/category_repo.dart';

class CategoryPortImpl implements CategoryPort {
  final CategoryRepo _repo;
  CategoryPortImpl(this._repo);

  @override
  Future<List<Category>> all() => _repo.findAll();

  @override
  Future<Category?> findById(int id) => _repo.findById(id);

  @override
  Future<int> create(Category category) async {
    final trimmed = category.name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('分类名称不能为空');
    }
    // 新分类还不存在，父级只需校验存在。
    if (category.parentId != null) {
      final parent = await _repo.findById(category.parentId!);
      if (parent == null) {
        throw NotFoundException('父分类 ${category.parentId} 不存在');
      }
    }
    return _repo.insert(category.copyWith(name: trimmed));
  }

  @override
  Future<void> update({
    required int id,
    required String name,
    int? parentId,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('分类名称不能为空');
    }
    final existing = await _repo.findById(id);
    if (existing == null) {
      throw NotFoundException('分类 $id 不存在');
    }
    await _validateParent(id, parentId);
    await _repo.update(Category(
      id: id,
      name: trimmed,
      parentId: parentId,
      icon: existing.icon,
      sortOrder: existing.sortOrder,
    ));
  }

  @override
  Future<void> changeParent({required int id, int? newParentId}) async {
    final existing = await _repo.findById(id);
    if (existing == null) {
      throw NotFoundException('分类 $id 不存在');
    }
    await _validateParent(id, newParentId);
    await _repo.update(Category(
      id: id,
      name: existing.name,
      parentId: newParentId,
      icon: existing.icon,
      sortOrder: existing.sortOrder,
    ));
  }

  @override
  Future<void> delete(int id) async {
    final existing = await _repo.findById(id);
    if (existing == null) {
      throw NotFoundException('分类 $id 不存在');
    }
    // 子分类上移到被删分类的父级，避免留下悬空的 parent_id。
    final all = await _repo.findAll();
    for (final child in all.where((c) => c.parentId == id)) {
      await _repo.update(Category(
        id: child.id,
        name: child.name,
        parentId: existing.parentId,
        icon: child.icon,
        sortOrder: child.sortOrder,
      ));
    }
    await _repo.delete(id);
  }

  /// 校验 [parentId] 能否作为 [id] 的父级。
  ///
  /// - 不能是自己；
  /// - 必须存在；
  /// - 不能是自己的后代（沿父链向上走不能遇到 [id]）。
  Future<void> _validateParent(int id, int? parentId) async {
    if (parentId == null) return;
    if (parentId == id) {
      throw const ValidationException('不能把分类设为自己的父分类');
    }
    final parent = await _repo.findById(parentId);
    if (parent == null) {
      throw NotFoundException('父分类 $parentId 不存在');
    }

    int? cursor = parent.parentId;
    var guard = 0;
    while (cursor != null && guard < 100) {
      if (cursor == id) {
        throw const ValidationException('不能把分类移动到它自己的子分类下');
      }
      final up = await _repo.findById(cursor);
      if (up == null) break;
      cursor = up.parentId;
      guard++;
    }
  }
}
