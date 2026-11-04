// 回归测试：新建物品保存后必须能返回，且重复触发保存不会重复创建。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_inventory/app/pages/item_edit_page.dart';
import 'package:my_inventory/core/di/port_registry.dart';
import 'package:my_inventory/modules/category/domain/entities/category.dart';
import 'package:my_inventory/modules/category/domain/ports/category_port.dart';
import 'package:my_inventory/modules/item/domain/entities/item.dart';
import 'package:my_inventory/modules/item/domain/ports/item_port.dart';
import 'package:my_inventory/modules/location/domain/entities/location.dart';
import 'package:my_inventory/modules/location/domain/ports/location_port.dart';
import 'package:my_inventory/modules/suggestion/domain/entities/candidate.dart';
import 'package:my_inventory/modules/suggestion/domain/entities/candidate_group.dart';
import 'package:my_inventory/modules/suggestion/domain/ports/suggestion_port.dart';
import 'package:my_inventory/modules/tag/domain/entities/tag.dart';
import 'package:my_inventory/modules/tag/domain/ports/tag_port.dart';

class FakeItemPort implements ItemPort {
  int createCalls = 0;
  int nextId = 1;

  @override
  Future<int> create(Item item) async {
    createCalls++;
    return nextId++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeCategoryPort implements CategoryPort {
  @override
  Future<List<Category>> all() async => const [];

  @override
  Future<int> create(Category category) async => 1;

  @override
  Future<Category?> findById(int id) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeLocationPort implements LocationPort {
  @override
  Future<List<LocationNode>> tree() async => const [];

  @override
  Future<Location?> findById(int id) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeTagPort implements TagPort {
  @override
  Future<List<Tag>> all() async => const [];

  @override
  Future<int> create(Tag tag) async => 1;

  @override
  Future<List<Tag>> listByItem(int itemId) async => const [];

  @override
  Future<void> attachToItem({required int tagId, required int itemId}) async {}

  @override
  Future<void> detachFromItem({required int tagId, required int itemId}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSuggestionPort implements SuggestionPort {
  bool throwOnFind = false;

  @override
  Future<List<Candidate>> findByExactName(String word) async {
    if (throwOnFind) throw StateError('模拟词库查询失败');
    return const [];
  }

  @override
  Future<List<CandidateGroup>> listGroups() async => const [
        CandidateGroup(
          key: CandidateGroups.otherKey,
          label: '其他',
          isSystem: true,
          sortOrder: 9999,
        ),
      ];

  @override
  Future<void> learnFromItem({
    required int itemId,
    required String word,
    String? group,
    int? existingCandidateId,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late FakeItemPort itemPort;
  late FakeSuggestionPort suggestionPort;

  setUp(() {
    SharedPreferences.setMockInitialValues({'learn_prompt_enabled': true});
    PortRegistry.instance.reset();
    itemPort = FakeItemPort();
    PortRegistry.instance.register<ItemPort>(itemPort);
    PortRegistry.instance.register<CategoryPort>(FakeCategoryPort());
    PortRegistry.instance.register<LocationPort>(FakeLocationPort());
    PortRegistry.instance.register<TagPort>(FakeTagPort());
    suggestionPort = FakeSuggestionPort();
    PortRegistry.instance.register<SuggestionPort>(suggestionPort);
  });

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                // 与 ItemsPage._createNew 一致：push<bool>
                onPressed: () => Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const ItemEditPage()),
                ),
                child: const Text('新建'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('新建'));
    await tester.pumpAndSettle();
  }

  testWidgets('保存后回到列表页，且只创建一次', (tester) async {
    await pumpHost(tester);
    expect(find.text('新建物品'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).first, '测试物品');

    // 同一帧内连点两次保存，模拟连点
    await tester.tap(find.text('保存'));
    await tester.tap(find.text('保存'));
    await tester.pump();

    // 处理学习弹窗
    await tester.pump(const Duration(milliseconds: 300));
    if (find.text('跳过').evaluate().isNotEmpty) {
      await tester.tap(find.text('跳过'));
      await tester.pumpAndSettle();
    }

    expect(tester.takeException(), isNull);
    expect(find.text('新建物品'), findsNothing, reason: '保存成功后应关闭新建页');
    expect(find.text('新建'), findsOneWidget, reason: '应回到列表页');
    expect(itemPort.createCalls, 1, reason: '连点保存不应重复创建');
  });

  testWidgets('保存过程中的异常不会把页面卡住', (tester) async {
    await pumpHost(tester);
    await tester.enterText(find.byType(TextFormField).first, '测试物品');

    // 让学习环节抛错，模拟词库查询异常
    suggestionPort.throwOnFind = true;

    await tester.tap(find.text('保存'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('新建物品'), findsNothing);
    expect(itemPort.createCalls, 1);
  });
}
