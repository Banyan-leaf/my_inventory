import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_inventory/app/widgets/tutorial_overlay.dart';
import 'package:my_inventory/core/tutorial/tutorial_anchors.dart';
import 'package:my_inventory/core/tutorial/tutorial_controller.dart';
import 'package:my_inventory/core/tutorial/tutorial_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TutorialController.instance.dismiss();
  });

  tearDown(() => TutorialController.instance.dismiss());

  testWidgets('箭头层挖空真实按钮：可以点到目标，其他区域被拦截', (tester) async {
    final controller = TutorialController.instance;
    var targetTaps = 0;
    var blockedTaps = 0;
    controller.start(TutorialTrackId.items);

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: Scaffold(
          body: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(
                  key: TutorialAnchors.itemsAddButton,
                  onPressed: () {
                    targetTaps++;
                    controller.signal(TutorialSignal.itemEditorOpened);
                  },
                  child: const Text('真实新增'),
                ),
                const SizedBox(width: 180),
                FilledButton(
                  onPressed: () => blockedTaps++,
                  child: const Text('被遮挡按钮'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('亲手完成一条录入工作流'), findsOneWidget);

    await tester.tap(find.text('开始录入'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(controller.currentStepId, 'itemsAdd');
    expect(find.text('打开新建物品表单'), findsWidgets);

    await tester.tap(find.text('被遮挡按钮'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 80));
    expect(blockedTaps, 0, reason: '挖空区域外的点击必须由引导层拦截');

    // 动画帧持续变化，采用定时 pump，不等待无限循环的箭头动画收敛。
    await tester.tap(find.byKey(TutorialAnchors.itemsAddButton));
    await tester.pump(const Duration(milliseconds: 80));
    expect(targetTaps, 1);
    expect(controller.currentStepId, 'itemsName');
    expect(find.text('写下物品名称'), findsOneWidget);
    expect(find.text('名称填好了'), findsOneWidget);

    controller.dismiss();
    await tester.pump();
  });

  testWidgets('名称未填写时继续按钮禁用，输入后才可推进', (tester) async {
    final controller = TutorialController.instance;
    controller.start(TutorialTrackId.items);
    controller.goToStep('itemsName');

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: TextField(
                key: TutorialAnchors.itemEditorNameField,
                onChanged: (value) => controller.signal(
                  TutorialSignal.itemNameChanged,
                  value: value,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));

    FilledButton continueButton() => tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('名称填好了'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(continueButton().onPressed, isNull);

    await tester.enterText(
      find.byKey(TutorialAnchors.itemEditorNameField),
      '充电线',
    );
    await tester.pump(const Duration(milliseconds: 80));
    expect(continueButton().onPressed, isNotNull);
    await tester.tap(find.text('名称填好了'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(controller.currentStepId, 'itemsSave');

    controller.dismiss();
    await tester.pump();
  });

  testWidgets('多选体验会同时开放多条可见物品行，而不是只允许点一行', (tester) async {
    final controller = TutorialController.instance;
    var firstTaps = 0;
    var secondTaps = 0;
    void updateSelection() {
      controller.signal(
        TutorialSignal.itemSelectionChanged,
        count: firstTaps + secondTaps,
      );
    }

    controller.start(TutorialTrackId.items);
    controller.signal(TutorialSignal.itemCreated, value: 101);
    controller.goToStep('itemsChoose');

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: Scaffold(
          body: Stack(
            children: [
              Positioned(
                top: 24,
                left: 24,
                right: 24,
                child: FilledButton(
                  key: TutorialAnchors.itemRowKey(101),
                  onPressed: () {
                    firstTaps++;
                    updateSelection();
                  },
                  child: const Text('第一件'),
                ),
              ),
              Positioned(
                bottom: 48,
                left: 24,
                right: 24,
                child: FilledButton(
                  key: TutorialAnchors.itemRowKey(102),
                  onPressed: () {
                    secondTaps++;
                    updateSelection();
                  },
                  child: const Text('第二件'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));

    await tester.tap(find.byKey(TutorialAnchors.itemRowKey(102)));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(TutorialAnchors.itemRowKey(101)));
    await tester.pump(const Duration(milliseconds: 80));

    expect(firstTaps, 1);
    expect(secondTaps, 1);
    expect(controller.observedCount, 2);
    expect(controller.canContinueManually, isTrue);

    controller.dismiss();
    await tester.pump();
  });

  testWidgets('桌面窗口录入时，停靠栏为表单让出空间而不覆盖后续字段', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1264, 689));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = TutorialController.instance;
    controller.start(TutorialTrackId.items);
    controller.goToStep('itemsName');

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: Scaffold(
          body: Column(
            children: [
              const SizedBox(height: 12),
              TextField(
                key: TutorialAnchors.itemEditorNameField,
                onChanged: (value) => controller.signal(
                  TutorialSignal.itemNameChanged,
                  value: value,
                ),
                decoration: const InputDecoration(labelText: '名称 *'),
              ),
              const SizedBox(height: 12),
              const TextField(decoration: InputDecoration(labelText: '别名（可选）')),
              const SizedBox(height: 12),
              const TextField(
                decoration: InputDecoration(labelText: '数量 / 单位'),
              ),
              const SizedBox(height: 12),
              const TextField(
                decoration: InputDecoration(labelText: '分类 / 位置 / 状态'),
              ),
              const SizedBox(height: 12),
              const Text('录入表单后续字段'),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));

    final nameRect = tester.getRect(
      find.byKey(TutorialAnchors.itemEditorNameField),
    );
    final lowerFieldRect = tester.getRect(find.text('录入表单后续字段'));
    final dockTitleRect = tester.getRect(find.text('写下物品名称'));
    expect(nameRect.bottom, lessThan(dockTitleRect.top));
    expect(
      lowerFieldRect.bottom,
      lessThan(dockTitleRect.top),
      reason: '录入表单的后续字段必须位于停靠栏上方，不能被卡片盖住',
    );
    expect(tester.takeException(), isNull);

    controller.dismiss();
    await tester.pump();
  });

  testWidgets('录入名称后可直接点击右上角保存，底层按钮不会被引导层拦截', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1264, 689));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = TutorialController.instance;
    var saveTaps = 0;
    controller.start(TutorialTrackId.items);
    controller.goToStep('itemsName');

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: Scaffold(
          appBar: AppBar(
            actions: [
              TextButton(
                key: TutorialAnchors.itemEditorSaveButton,
                onPressed: () {
                  saveTaps++;
                  controller.signal(TutorialSignal.itemCreated, value: 88);
                },
                child: const Text('保存'),
              ),
            ],
          ),
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              key: TutorialAnchors.itemEditorNameField,
              onChanged: (value) => controller.signal(
                TutorialSignal.itemNameChanged,
                value: value,
              ),
              decoration: const InputDecoration(labelText: '名称 *'),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));

    await tester.enterText(
      find.byKey(TutorialAnchors.itemEditorNameField),
      '充电线',
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byKey(TutorialAnchors.itemEditorSaveButton));
    await tester.pump(const Duration(milliseconds: 80));

    expect(saveTaps, 1);
    expect(controller.targetItemId, 88);
    expect(controller.currentStepId, 'itemsLongPress');

    controller.dismiss();
    await tester.pump();
  });

  testWidgets('桌面窗口重命名时，弹窗内容与确认按钮都位于停靠栏上方', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1264, 689));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = TutorialController.instance;
    var confirmTaps = 0;
    controller.start(TutorialTrackId.items);
    controller.goToStep('itemsRenameField');

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
        home: Scaffold(
          body: Center(
            child: AlertDialog(
              title: const Text('重命名物品'),
              content: TextFormField(
                key: TutorialAnchors.dialogTextField,
                autofocus: true,
                onChanged: (value) => controller.signal(
                  TutorialSignal.itemRenameTextChanged,
                  value: value,
                ),
                decoration: const InputDecoration(labelText: '新名称'),
              ),
              actions: [
                TextButton(onPressed: () {}, child: const Text('取消')),
                FilledButton(
                  key: TutorialAnchors.dialogConfirmButton,
                  onPressed: () {
                    confirmTaps++;
                    controller.signal(
                      TutorialSignal.itemRenamed,
                      value: '桌面快充线',
                    );
                  },
                  child: const Text('确定'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));

    final dialogRect = tester.getRect(find.byType(AlertDialog));
    final confirmRect = tester.getRect(
      find.byKey(TutorialAnchors.dialogConfirmButton),
    );
    final dockTitleRect = tester.getRect(find.text('输入一个更容易认出的新名称'));
    expect(dialogRect.bottom, lessThan(dockTitleRect.top));
    expect(confirmRect.bottom, lessThan(dockTitleRect.top));
    expect(tester.takeException(), isNull);

    // 仍停留在输入步骤时也应能直接点确定，不要求先点停靠栏继续。
    await tester.tap(find.byKey(TutorialAnchors.dialogConfirmButton));
    await tester.pump(const Duration(milliseconds: 80));
    expect(confirmTaps, 1, reason: '确认按钮必须能穿过挖空区域并响应点击');
    expect(controller.currentStepId, 'itemsSecondAdd');

    controller.dismiss();
    await tester.pump();
  });
}
