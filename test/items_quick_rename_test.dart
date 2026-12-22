import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/app/pages/items_page.dart';
import 'package:my_inventory/app/widgets/tutorial_overlay.dart';
import 'package:my_inventory/core/di/port_registry.dart';
import 'package:my_inventory/core/tutorial/tutorial_anchors.dart';
import 'package:my_inventory/core/tutorial/tutorial_controller.dart';
import 'package:my_inventory/core/tutorial/tutorial_models.dart';
import 'package:my_inventory/modules/category/domain/entities/category.dart';
import 'package:my_inventory/modules/category/domain/ports/category_port.dart';
import 'package:my_inventory/modules/item/domain/entities/item.dart';
import 'package:my_inventory/modules/item/domain/ports/item_port.dart';
import 'package:my_inventory/modules/location/domain/ports/location_port.dart';
import 'package:my_inventory/modules/status/domain/entities/item_status.dart';
import 'package:my_inventory/modules/status/domain/ports/status_port.dart';
import 'package:my_inventory/modules/tag/domain/entities/tag.dart';
import 'package:my_inventory/modules/tag/domain/ports/tag_port.dart';

class _ItemPort implements ItemPort {
  List<String> names = ['充电线'];
  int renameCalls = 0;

  String get name => names.first;

  @override
  Future<List<ItemBrief>> listBriefs({
    ItemQuery query = const ItemQuery(),
  }) async => [
    for (var i = 0; i < names.length; i++)
      ItemBrief(id: i + 1, name: names[i], status: Item.statusInStock),
  ];

  @override
  Future<void> rename({required int id, required String name}) async {
    renameCalls++;
    names[id - 1] = name;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CategoryPort implements CategoryPort {
  @override
  Future<List<Category>> all() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LocationPort implements LocationPort {
  @override
  Future<List<LocationNode>> tree() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StatusPort implements StatusPort {
  @override
  Future<List<ItemStatus>> all() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TagPort implements TagPort {
  @override
  Future<List<Tag>> listByItem(int itemId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('长按物品可以只改名并立即刷新列表', (tester) async {
    TutorialController.instance.dismiss();
    PortRegistry.instance.reset();
    final items = _ItemPort();
    PortRegistry.instance.register<ItemPort>(items);
    PortRegistry.instance.register<CategoryPort>(_CategoryPort());
    PortRegistry.instance.register<LocationPort>(_LocationPort());
    PortRegistry.instance.register<StatusPort>(_StatusPort());
    PortRegistry.instance.register<TagPort>(_TagPort());

    await tester.pumpWidget(const MaterialApp(home: ItemsPage()));
    await tester.pumpAndSettle();
    expect(find.text('充电线'), findsOneWidget);

    await tester.longPress(find.text('充电线'));
    await tester.pumpAndSettle();
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('进入多选'), findsOneWidget);

    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    expect(find.text('重命名物品'), findsOneWidget);

    await tester.enterText(
      find.byKey(TutorialAnchors.dialogTextField),
      '桌面快充线',
    );
    await tester.tap(find.byKey(TutorialAnchors.dialogConfirmButton));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(items.renameCalls, 1);
    expect(items.name, '桌面快充线');
    expect(find.text('桌面快充线'), findsOneWidget);
    expect(find.text('重命名物品'), findsNothing);
  });

  testWidgets('鼠标可以长按引导层下的真实物品行并打开重命名菜单', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1264, 689));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    TutorialController.instance.dismiss();
    PortRegistry.instance.reset();
    final items = _ItemPort()..names = [for (var i = 1; i <= 35; i++) '物品 $i'];
    PortRegistry.instance.register<ItemPort>(items);
    PortRegistry.instance.register<CategoryPort>(_CategoryPort());
    PortRegistry.instance.register<LocationPort>(_LocationPort());
    PortRegistry.instance.register<StatusPort>(_StatusPort());
    PortRegistry.instance.register<TagPort>(_TagPort());

    final tutorial = TutorialController.instance;
    tutorial.start(TutorialTrackId.items);
    tutorial.signal(TutorialSignal.itemCreated, value: 35);
    tutorial.goToStep('itemsLongPress');

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: const ItemsPage(),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final target = find.byKey(TutorialAnchors.itemRowKey(35));
    expect(target, findsOneWidget, reason: '新录入的物品应被滚动到可见区域');
    final targetRect = tester.getRect(target);
    expect(targetRect.top, greaterThanOrEqualTo(0));
    expect(targetRect.bottom, lessThan(689));

    await tester.longPress(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(tutorial.currentStepId, 'itemsRenameAction');
    expect(find.text('重命名'), findsOneWidget);

    tutorial.dismiss();
    await tester.pump();
  });

  testWidgets('鼠标直接点击高亮物品行会进入重命名，而不是误开编辑页', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1264, 689));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    TutorialController.instance.dismiss();
    PortRegistry.instance.reset();
    final items = _ItemPort()..names = [for (var i = 1; i <= 35; i++) '物品 $i'];
    PortRegistry.instance.register<ItemPort>(items);
    PortRegistry.instance.register<CategoryPort>(_CategoryPort());
    PortRegistry.instance.register<LocationPort>(_LocationPort());
    PortRegistry.instance.register<StatusPort>(_StatusPort());
    PortRegistry.instance.register<TagPort>(_TagPort());

    final tutorial = TutorialController.instance;
    tutorial.start(TutorialTrackId.items);
    tutorial.signal(TutorialSignal.itemCreated, value: 35);
    tutorial.goToStep('itemsLongPress');
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: const ItemsPage(),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final target = find.byKey(TutorialAnchors.itemRowKey(35));
    expect(target, findsOneWidget);
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    expect(tutorial.currentStepId, 'itemsRenameField');
    expect(find.text('重命名物品'), findsOneWidget);
    expect(find.text('编辑物品'), findsNothing);

    tutorial.dismiss();
    await tester.pump();
  });
}
