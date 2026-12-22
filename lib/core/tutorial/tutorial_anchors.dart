/// 模块：core / tutorial
/// 职责：真实控件与引导层之间共享的 GlobalKey。
///
/// 每个逻辑目标同一时刻只应挂在一个控件上；动态行（物品行、位置行）
/// 也只给控制器正在追踪的那一条挂 Key，避免重复。
library;

import 'package:flutter/widgets.dart';

import 'tutorial_models.dart';

class TutorialAnchors {
  TutorialAnchors._();

  static final Map<TutorialTarget, GlobalKey> _keys = {
    for (final target in TutorialTarget.values)
      target: GlobalKey(debugLabel: 'tutorial_${target.name}'),
  };

  static GlobalKey keyFor(TutorialTarget target) => _keys[target]!;

  static GlobalKey get itemsAddButton => keyFor(TutorialTarget.itemsAddButton);
  static GlobalKey get itemsMultiSelectButton =>
      keyFor(TutorialTarget.itemsMultiSelectButton);
  static GlobalKey get itemsBulkStatusButton =>
      keyFor(TutorialTarget.itemsBulkStatusButton);
  static final Map<int, GlobalKey> _itemRows = {};
  static GlobalKey itemRowKey(int itemId) => _itemRows.putIfAbsent(
    itemId,
    () => GlobalKey(debugLabel: 'tutorial_item_row_$itemId'),
  );
  static Iterable<GlobalKey> get itemRowKeys => _itemRows.values;
  static GlobalKey get itemEditorNameField =>
      keyFor(TutorialTarget.itemEditorNameField);
  static GlobalKey get itemEditorSaveButton =>
      keyFor(TutorialTarget.itemEditorSaveButton);
  static GlobalKey get itemActionRename =>
      keyFor(TutorialTarget.itemActionRename);
  static GlobalKey get dialogTextField =>
      keyFor(TutorialTarget.dialogTextField);
  static GlobalKey get dialogConfirmButton =>
      keyFor(TutorialTarget.dialogConfirmButton);
  static GlobalKey get statusOption => keyFor(TutorialTarget.statusOption);

  static GlobalKey get locationsAddButton =>
      keyFor(TutorialTarget.locationsAddButton);
  static GlobalKey get locationsMultiSelectButton =>
      keyFor(TutorialTarget.locationsMultiSelectButton);
  static GlobalKey get locationsExitSelectButton =>
      keyFor(TutorialTarget.locationsExitSelectButton);
  static final Map<int, GlobalKey> _locationRows = {};
  static GlobalKey locationRowKey(int locationId) => _locationRows.putIfAbsent(
    locationId,
    () => GlobalKey(debugLabel: 'tutorial_location_row_$locationId'),
  );
  static Iterable<GlobalKey> get locationRowKeys => _locationRows.values;
  static GlobalKey get locationActionRename =>
      keyFor(TutorialTarget.locationActionRename);

  static GlobalKey get suggestSearchField =>
      keyFor(TutorialTarget.suggestSearchField);
  static GlobalKey get suggestResult => keyFor(TutorialTarget.suggestResult);
  static GlobalKey get suggestCreateAnother =>
      keyFor(TutorialTarget.suggestCreateAnother);

  static GlobalKey get statsRefreshButton =>
      keyFor(TutorialTarget.statsRefreshButton);
  static GlobalKey get statsOverview => keyFor(TutorialTarget.statsOverview);
  static GlobalKey get settingsAppearanceTile =>
      keyFor(TutorialTarget.settingsAppearanceTile);
  static GlobalKey get settingsThemeSystemOption =>
      keyFor(TutorialTarget.settingsThemeSystemOption);
}
