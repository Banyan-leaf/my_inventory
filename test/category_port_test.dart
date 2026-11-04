// 回归测试：分类编辑（改名 / 改父级）、防环校验、删除时子分类上移。
import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/core/error/app_exception.dart';
import 'package:my_inventory/modules/category/data/port/category_port_impl.dart';
import 'package:my_inventory/modules/category/domain/entities/category.dart';
import 'package:my_inventory/modules/category/domain/ports/category_repo.dart';

class _FakeCategoryRepo implements CategoryRepo {
  final List<Category> categories;
  int _nextId;

  _FakeCategoryRepo(this.categories, {int? nextId})
      : _nextId = nextId ?? categories.length + 1;

  @override
  Future<List<Category>> findAll() async => List<Category>.of(categories);

  @override
  Future<Category?> findById(int id) async {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  @override
  Future<int> insert(Category category) async {
    final id = category.id ?? _nextId++;
    categories.add(Category(
      id: id,
      name: category.name,
      parentId: category.parentId,
      icon: category.icon,
      sortOrder: category.sortOrder,
    ));
    return id;
  }

  @override
  Future<void> update(Category category) async {
    final i = categories.indexWhere((c) => c.id == category.id);
    if (i >= 0) categories[i] = category;
  }

  @override
  Future<void> delete(int id) async {
    categories.removeWhere((c) => c.id == id);
  }
}

void main() {
  late _FakeCategoryRepo repo;
  late CategoryPortImpl port;

  setUp(() {
    repo = _FakeCategoryRepo([
      const Category(id: 1, name: '书籍', icon: 'book', sortOrder: 3),
      const Category(id: 2, name: '小说', parentId: 1),
      const Category(id: 3, name: '科幻', parentId: 2),
      const Category(id: 4, name: '数码'),
    ]);
    port = CategoryPortImpl(repo);
  });

  test('编辑：改名并移到顶级', () async {
    await port.update(id: 2, name: '小说类', parentId: null);

    final c = await repo.findById(2);
    expect(c!.name, '小说类');
    expect(c.parentId, isNull);
  });

  test('编辑：保留 icon / sortOrder', () async {
    await port.update(id: 1, name: '书', parentId: 4);

    final c = await repo.findById(1);
    expect(c!.icon, 'book');
    expect(c.sortOrder, 3);
    expect(c.parentId, 4);
  });

  test('不能把分类设为自己的父级', () async {
    await expectLater(
      port.update(id: 1, name: '书籍', parentId: 1),
      throwsA(isA<ValidationException>()),
    );
  });

  test('不能挂到自己的后代下（防环）', () async {
    await expectLater(
      port.update(id: 1, name: '书籍', parentId: 3),
      throwsA(isA<ValidationException>()),
    );
  });

  test('父级不存在时报错', () async {
    await expectLater(
      port.update(id: 2, name: '小说', parentId: 99),
      throwsA(isA<NotFoundException>()),
    );
  });

  test('新增时父级不存在报错', () async {
    await expectLater(
      port.create(const Category(name: '新分类', parentId: 99)),
      throwsA(isA<NotFoundException>()),
    );
  });

  test('changeParent 只改父级并保留名称', () async {
    await port.changeParent(id: 3, newParentId: null);

    final c = await repo.findById(3);
    expect(c!.name, '科幻');
    expect(c.parentId, isNull);
  });

  test('删除中间分类：子分类上移到祖父级', () async {
    await port.delete(2);

    expect(await repo.findById(2), isNull);
    final child = await repo.findById(3);
    expect(child!.parentId, 1);
  });

  test('删除根分类：子分类变为顶级', () async {
    await port.delete(1);

    expect(await repo.findById(1), isNull);
    final child = await repo.findById(2);
    expect(child!.parentId, isNull);
  });

  test('删除不存在的分类报错', () async {
    await expectLater(
      port.delete(99),
      throwsA(isA<NotFoundException>()),
    );
  });
}
