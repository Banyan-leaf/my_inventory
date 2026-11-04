// 回归测试：分类管理页——编辑父分类、多选批量改父级。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/app/pages/category_page.dart';
import 'package:my_inventory/core/di/port_registry.dart';
import 'package:my_inventory/modules/category/data/port/category_port_impl.dart';
import 'package:my_inventory/modules/category/domain/entities/category.dart';
import 'package:my_inventory/modules/category/domain/ports/category_port.dart';
import 'package:my_inventory/modules/category/domain/ports/category_repo.dart';

class _MemCategoryRepo implements CategoryRepo {
  _MemCategoryRepo(this.categories);

  final List<Category> categories;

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
    categories.add(category);
    return category.id ?? categories.length;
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
  late _MemCategoryRepo repo;

  setUp(() {
    repo = _MemCategoryRepo([
      const Category(id: 1, name: '书籍'),
      const Category(id: 2, name: '小说', parentId: 1),
      const Category(id: 3, name: '数码'),
    ]);
    PortRegistry.instance.reset();
    PortRegistry.instance.register<CategoryPort>(CategoryPortImpl(repo));
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: CategoryPage()));
    await tester.pumpAndSettle();
  }

  testWidgets('树形展示 + 编辑里可以改父分类', (tester) async {
    await pumpPage(tester);

    expect(find.text('书籍'), findsOneWidget);
    expect(find.text('小说'), findsOneWidget);
    // 子分类有完整路径副标题
    expect(find.text('书籍 / 小说'), findsOneWidget);

    // 点行进入编辑
    await tester.tap(find.text('小说'));
    await tester.pumpAndSettle();
    expect(find.text('编辑分类'), findsOneWidget);

    // 父分类改为顶级
    await tester.tap(find.byType(DropdownButtonFormField<int?>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('（无，顶级分类）').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    final updated = await repo.findById(2);
    expect(updated!.parentId, isNull);
    // 页面已刷新：不再有"书籍 / 小说"副标题
    expect(find.text('书籍 / 小说'), findsNothing);
  });

  testWidgets('多选后可以批量改父级', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.checklist));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNWidgets(3));

    // 选中"小说"（第 2 行）
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();
    expect(find.text('已选 1'), findsOneWidget);

    await tester.tap(find.text('改父分类'));
    await tester.pumpAndSettle();
    expect(find.text('把 1 个分类移到…'), findsOneWidget);
    expect(find.text('顶级分类'), findsOneWidget);

    await tester.tap(find.text('顶级分类'));
    await tester.pumpAndSettle();

    final updated = await repo.findById(2);
    expect(updated!.parentId, isNull);
    expect(find.text('已选 1'), findsNothing);
  });
}
