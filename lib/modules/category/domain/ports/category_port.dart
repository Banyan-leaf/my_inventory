/// 模块：category / domain / ports
/// 职责：分类模块对外契约。
/// 约束：变更视为破坏性变更。
library;

import '../entities/category.dart';

/// 分类模块对外端口。
abstract class CategoryPort {
  /// 返回所有分类，按 sortOrder 升序、name 升序。
  Future<List<Category>> all();

  /// 按 id 查询。不存在返回 null。
  Future<Category?> findById(int id);

  /// 新增分类，返回新 id。name 为空抛 ValidationException。
  Future<int> create(Category category);

  /// 更新名称与父级（编辑分类）。
  ///
  /// [parentId] 为 null 表示顶级分类。
  /// 校验：名称非空、分类存在、父级存在、不能挂到自己或自己的后代下。
  /// id 不存在抛 NotFoundException，非法父级抛 ValidationException。
  Future<void> update({
    required int id,
    required String name,
    int? parentId,
  });

  /// 仅变更父级（批量移动用），名称不变。
  ///
  /// [newParentId] 为 null 表示移到顶级。校验规则同 [update]。
  Future<void> changeParent({required int id, int? newParentId});

  /// 删除分类。
  ///
  /// 子分类会被上移到被删分类的父级（父级为空则变为顶级），
  /// 物品的 category_id 由调用方负责清空。
  /// id 不存在抛 NotFoundException。
  Future<void> delete(int id);
}