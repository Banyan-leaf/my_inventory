import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_inventory/core/tutorial/tutorial_controller.dart';
import 'package:my_inventory/core/tutorial/tutorial_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TutorialController.instance.dismiss();
  });

  tearDown(() => TutorialController.instance.dismiss());

  test('物品课只有发生真实操作才推进，完整流程可毕业', () async {
    final c = TutorialController.instance;
    c.start(TutorialTrackId.items);
    expect(c.isRunning, isTrue);
    expect(c.requestedTab, 0);
    expect(c.currentStepId, 'items');

    c.next();
    expect(c.currentStepId, 'itemsAdd');

    // 动作步骤不能靠点“下一步”混过去，无关信号也不生效。
    c.next();
    c.signal(TutorialSignal.itemNameChanged, value: '无关注入');
    expect(c.currentStepId, 'itemsAdd');
    c.signal(TutorialSignal.itemEditorOpened);
    expect(c.currentStepId, 'itemsName');

    c.next();
    expect(c.currentStepId, 'itemsName');
    c.signal(TutorialSignal.itemNameChanged, value: '   ');
    expect(c.canContinueManually, isFalse);
    c.signal(TutorialSignal.itemNameChanged, value: '充电线');
    expect(c.canContinueManually, isTrue);
    c.next();
    expect(c.currentStepId, 'itemsSave');

    c.signal(TutorialSignal.itemCreated, value: 42);
    expect(c.targetItemId, 42);
    expect(c.currentStepId, 'itemsLongPress');

    c.signal(TutorialSignal.itemActionsOpened);
    expect(c.currentStepId, 'itemsRenameAction');
    c.signal(TutorialSignal.itemRenameDialogOpened);
    expect(c.currentStepId, 'itemsRenameField');
    c.signal(TutorialSignal.itemRenameTextChanged, value: '桌面充电线');
    c.next();
    expect(c.currentStepId, 'itemsRenameConfirm');
    c.signal(TutorialSignal.itemRenamed, value: '桌面充电线');
    expect(c.targetItemName, '桌面充电线');
    expect(c.currentStepId, 'itemsSecondAdd');

    // 第二件真实物品为多选提供第二个可选行。
    c.signal(TutorialSignal.itemEditorOpened);
    expect(c.currentStepId, 'itemsSecondName');
    c.signal(TutorialSignal.itemNameChanged, value: '鼠标');
    expect(c.canContinueManually, isTrue);
    c.next();
    expect(c.currentStepId, 'itemsSecondSave');
    c.signal(TutorialSignal.itemCreated, value: 43);
    expect(c.targetItemId, 43);
    expect(c.currentStepId, 'itemsEnterMulti');

    c.signal(TutorialSignal.itemsSelectModeEntered);
    expect(c.currentStepId, 'itemsChoose');
    c.signal(TutorialSignal.itemSelectionChanged, count: 0);
    expect(c.canContinueManually, isFalse);
    c.signal(TutorialSignal.itemSelectionChanged, count: 1);
    expect(c.canContinueManually, isFalse, reason: '多选课必须真正选满两件');
    c.signal(TutorialSignal.itemSelectionChanged, count: 2);
    expect(c.canContinueManually, isTrue);
    c.next();
    expect(c.currentStepId, 'itemsBulkStatus');
    c.signal(TutorialSignal.itemsStatusDialogOpened);
    expect(c.currentStepId, 'itemsPickStatus');
    c.signal(TutorialSignal.itemsStatusApplied);

    expect(c.isFinished, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(await TutorialProgress.completedTrackNames(), contains('items'));
  });

  test('在名称输入框按回车可直接完成重命名并进入第二件录入', () {
    final c = TutorialController.instance;
    c.start(TutorialTrackId.items);
    c.goToStep('itemsRenameField');
    c.signal(TutorialSignal.itemRenamed, value: '新名字');
    expect(c.currentStepId, 'itemsSecondAdd');
  });

  test('录入名称后可直接点保存，不要求先点引导栏继续', () {
    final c = TutorialController.instance;
    c.start(TutorialTrackId.items);
    c.goToStep('itemsName');
    c.signal(TutorialSignal.itemNameChanged, value: '充电线');
    c.signal(TutorialSignal.itemCreated, value: 77);
    expect(c.targetItemId, 77);
    expect(c.currentStepId, 'itemsLongPress');

    c.start(TutorialTrackId.items);
    c.goToStep('itemsSecondName');
    c.signal(TutorialSignal.itemNameChanged, value: '鼠标');
    c.signal(TutorialSignal.itemCreated, value: 78);
    expect(c.targetItemId, 78);
    expect(c.currentStepId, 'itemsEnterMulti');
  });

  test('联想课支持未录入、已录入和无候选三条真实分支', () {
    final c = TutorialController.instance;
    c.start(TutorialTrackId.suggest);
    expect(c.requestedTab, 2);
    c.next();
    c.signal(TutorialSignal.suggestionResultsShown);
    expect(c.currentStepId, 'suggestPick');
    c.signal(TutorialSignal.suggestionActionSheetOpened);
    expect(c.currentStepId, 'suggestPickRecorded');
    c.signal(TutorialSignal.suggestionCreateDialogOpened);
    expect(c.currentStepId, 'suggestConfirm');
    c.signal(TutorialSignal.suggestionItemCreated);
    expect(c.isFinished, isTrue);

    c.start(TutorialTrackId.suggest);
    c.goToStep('suggestPick');
    c.signal(TutorialSignal.suggestionDirectEditorOpened);
    expect(c.currentStepId, 'suggestDirectSave');
    c.signal(TutorialSignal.itemCreated, value: 9);
    expect(c.isFinished, isTrue);
  });

  test('跳过只用于无法操作时的退路，不替代正常信号', () {
    final c = TutorialController.instance;
    c.start(TutorialTrackId.insights);
    expect(c.currentStepId, 'insights');
    c.next();
    expect(c.currentStepId, 'insights');
    c.skipCurrent();
    expect(c.currentStepId, 'insightsExplore');
    c.next();
    expect(c.isFinished, isTrue);
  });

  test('首次启动只自动提示一次', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await TutorialProgress.claimFirstRun(), isTrue);
    expect(await TutorialProgress.claimFirstRun(), isFalse);
  });
}
