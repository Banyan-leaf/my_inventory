// 回归测试：物品多选批量改分类 + 分类选择对话框返回值。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/app/pages/widgets/pick_category_dialog.dart';
import 'package:my_inventory/core/di/port_registry.dart';
import 'package:my_inventory/modules/category/domain/entities/category.dart';
import 'package:my_inventory/modules/category/domain/ports/category_port.dart';
import 'package:my_inventory/modules/item/data/port/item_port_impl.dart';
import 'package:my_inventory/modules/item/domain/ports/item_repo.dart';

class _FakeCategoryPort implements CategoryPort {
  final Map<int, Category> categories;

  _FakeCategoryPort(this.categories);

  @override
  Future<List<Category>> all() async => categories.values.toList();

  @override
  Future<Category?> findById(int id) async => categories[id];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeItemRepo implements ItemRepo {
  List<int>? updatedIds;
  int? updatedCategoryId;
  bool called = false;

  @override
  Future<void> bulkUpdateCategory(List<int> ids, int? categoryId) async {
    called = true;
    updatedIds = ids;
    updatedCategoryId = categoryId;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    PortRegistry.instance.reset();
  });

  group('ItemPort.bulkUpdateCategory', () {
    test('null 表示改为未分类', () async {
      final repo = _FakeItemRepo();
      PortRegistry.instance.register<CategoryPort>(_FakeCategoryPort({}));
      final port = ItemPortImpl(repo);

      await port.bulkUpdateCategory(itemIds: [1, 2], categoryId: null);

      expect(repo.called, isTrue);
      expect(repo.updatedIds, [1, 2]);
      expect(repo.updatedCategoryId, isNull);
    });

    test('分类存在时透传 id', () async {
      final repo = _FakeItemRepo();
      PortRegistry.instance.register<CategoryPort>(
        _FakeCategoryPort({
          3: const Category(id: 3, name: '书籍'),
        }),
      );
      final port = ItemPortImpl(repo);

      await port.bulkUpdateCategory(itemIds: [1], categoryId: 3);

      expect(repo.updatedCategoryId, 3);
    });

    test('分类不存在时报错且不写库', () async {
      final repo = _FakeItemRepo();
      PortRegistry.instance.register<CategoryPort>(_FakeCategoryPort({}));
      final port = ItemPortImpl(repo);

      await expectLater(
        port.bulkUpdateCategory(itemIds: [1], categoryId: 99),
        throwsA(isA<Exception>()),
      );
      expect(repo.called, isFalse);
    });

    test('空选择静默返回', () async {
      final repo = _FakeItemRepo();
      PortRegistry.instance.register<CategoryPort>(_FakeCategoryPort({}));
      final port = ItemPortImpl(repo);

      await port.bulkUpdateCategory(itemIds: const [], categoryId: 3);

      expect(repo.called, isFalse);
    });
  });

  group('showPickCategoryDialog', () {
    Future<int> open(
      WidgetTester tester,
      Future<void> Function(WidgetTester) pick, {
      int? currentId,
      Set<int> excludeIds = const {},
      String noneLabel = '未分类',
    }) async {
      PortRegistry.instance.reset();
      PortRegistry.instance.register<CategoryPort>(
        _FakeCategoryPort({
          1: const Category(id: 1, name: '书籍'),
          2: const Category(id: 2, name: '小说', parentId: 1),
          3: const Category(id: 3, name: '数码'),
        }),
      );

      late int result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showPickCategoryDialog(
                      ctx,
                      title: '把 2 件物品改为…',
                      currentId: currentId,
                      excludeIds: excludeIds,
                      noneLabel: noneLabel,
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await pick(tester);
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('显示未分类与层级路径，选中返回分类 id', (tester) async {
      final r = await open(tester, (t) async {
        expect(find.text('未分类'), findsOneWidget);
        expect(find.text('书籍'), findsOneWidget);
        expect(find.text('书籍 / 小说'), findsOneWidget);
        // 批量修改时当前分类未知，不应错误地把"未分类"打勾
        expect(find.byIcon(Icons.check), findsNothing);
        await t.tap(find.text('书籍 / 小说'));
      });
      expect(r, 2);
    });

    testWidgets('选未分类返回 kCategoryUnclassified', (tester) async {
      final r = await open(tester, (t) async {
        await t.tap(find.text('未分类'));
      });
      expect(r, kCategoryUnclassified);
      expect(r, isNot(kCategoryPickCancelled));
    });

    testWidgets('传 currentId 时给对应项打勾', (tester) async {
      await open(
        tester,
        (t) async {
          expect(find.byIcon(Icons.check), findsOneWidget);
          await t.tapAt(const Offset(10, 10));
        },
        currentId: kCategoryUnclassified,
      );
    });

    testWidgets('excludeIds 排除选中项', (tester) async {
      await open(
        tester,
        (t) async {
          expect(find.text('书籍 / 小说'), findsNothing);
          expect(find.text('书籍'), findsOneWidget);
          expect(find.text('数码'), findsOneWidget);
          await t.tapAt(const Offset(10, 10));
        },
        excludeIds: {2},
      );
    });

    testWidgets('自定义 noneLabel（选父级时用"顶级分类"）', (tester) async {
      final r = await open(
        tester,
        (t) async {
          expect(find.text('顶级分类'), findsOneWidget);
          await t.tap(find.text('顶级分类'));
        },
        noneLabel: '顶级分类',
      );
      expect(r, kCategoryNone);
    });

    testWidgets('点遮罩关闭返回取消', (tester) async {
      final r = await open(tester, (t) async {
        await t.tapAt(const Offset(10, 10));
      });
      expect(r, kCategoryPickCancelled);
    });
  });
}
