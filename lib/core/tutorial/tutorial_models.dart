/// 模块：core / tutorial
/// 职责：互动新手营的静态模型与课程数据。
///
/// 这里的文字只描述“让用户亲手做什么”。真正的页面跳转、高亮和
/// 操作完成判定分别由 [TutorialController] 与 [TutorialOverlayHost] 负责。
library;

import 'package:flutter/material.dart';

/// 可被教程定位的真实界面元素。
enum TutorialTarget {
  // 物品页
  itemsAddButton,
  itemsMultiSelectButton,
  itemsBulkStatusButton,
  itemRow,
  itemEditorNameField,
  itemEditorSaveButton,
  itemActionRename,
  dialogTextField,
  dialogConfirmButton,
  statusOption,

  // 位置页
  locationsAddButton,
  locationsMultiSelectButton,
  locationsExitSelectButton,
  locationRow,
  locationActionRename,

  // 联想页
  suggestSearchField,
  suggestResult,
  suggestCreateAnother,

  // 统计与设置
  statsRefreshButton,
  statsOverview,
  settingsAppearanceTile,
  settingsThemeSystemOption,
}

/// 页面在用户真实操作后发出的完成信号。
///
/// 信号只说明“动作发生了”，是否推进课程由 [TutorialController] 判断，
/// 这样误点别的按钮不会让步骤跳过去。
enum TutorialSignal {
  itemEditorOpened,
  itemNameChanged,
  itemCreated,
  itemActionsOpened,
  itemRenameDialogOpened,
  itemRenameTextChanged,
  itemRenamed,
  itemsSelectModeEntered,
  itemSelectionChanged,
  itemsSelectModeExited,
  itemsStatusDialogOpened,
  itemsStatusApplied,

  locationAddDialogOpened,
  locationAddTextChanged,
  locationCreated,
  locationActionsOpened,
  locationRenameDialogOpened,
  locationRenameTextChanged,
  locationRenamed,
  locationsSelectModeEntered,
  locationSelectionChanged,
  locationsSelectModeExited,

  suggestionResultsShown,
  suggestionActionSheetOpened,
  suggestionCreateDialogOpened,
  suggestionCreateCancelled,
  suggestionItemCreated,
  suggestionDirectEditorOpened,

  statsRefreshed,
  settingsAppearanceOpened,
  settingsThemeApplied,
}

/// 课程标识。持久化时使用枚举名，不要随意改名。
enum TutorialTrackId { items, locations, suggest, insights, settings }

enum TutorialStatus { idle, running, finished }

/// 课程中的一个步骤。
class TutorialStep {
  final String id;
  final String title;
  final String body;

  /// 需要高亮的真实控件；为空时卡片居中显示。
  final TutorialTarget? target;

  /// 收到该信号后自动进入下一步。为空表示由卡片按钮推进。
  final TutorialSignal? advanceOn;

  /// 只观察、不自动推进的信号。配合 [observeMinimumCount] 启用按钮。
  final TutorialSignal? observeSignal;

  /// 观察类步骤至少需要达到的数量（例如至少勾选 1 件）。
  final int observeMinimumCount;

  final String primaryLabel;
  final String waitLabel;

  /// 强制下一步为指定步骤，用于同一课程的快捷分支。
  final String? nextId;

  /// 完成本步骤后即结束全程（用于不会回到线性下一步的分支）。
  final bool finishHere;

  const TutorialStep({
    required this.id,
    required this.title,
    required this.body,
    this.target,
    this.advanceOn,
    this.observeSignal,
    this.observeMinimumCount = 0,
    this.primaryLabel = '下一步',
    this.waitLabel = '请按箭头操作',
    this.nextId,
    this.finishHere = false,
  });

  bool get isActionStep => advanceOn != null || observeSignal != null;
}

/// 一个可单独重玩的互动章节。
class TutorialTrack {
  final TutorialTrackId id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int homeTab;
  final String duration;
  final List<TutorialStep> steps;

  const TutorialTrack({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.homeTab,
    required this.duration,
    required this.steps,
  });
}

const String kItemsTrackId = 'items';
const String kLocationsTrackId = 'locations';
const String kSuggestTrackId = 'suggest';
const String kInsightsTrackId = 'insights';
const String kSettingsTrackId = 'settings';

const List<TutorialTrack> tutorialTracks = [
  TutorialTrack(
    id: TutorialTrackId.items,
    title: '录入、重命名与多选',
    subtitle: '在物品页亲手完成一条完整工作流',
    icon: Icons.inventory_2_outlined,
    color: Color(0xFF00897B),
    homeTab: 0,
    duration: '约 2 分钟',
    steps: [
      TutorialStep(
        id: kItemsTrackId,
        title: '亲手完成一条录入工作流',
        body:
            '我们会录入两件真实物品：第一件用来练习长按改名，第二件用来实现真正的多选。跟着移动的箭头和挖空区域操作，完成后会自动进入下一步。',
        primaryLabel: '开始录入',
      ),
      TutorialStep(
        id: 'itemsAdd',
        title: '打开新建物品表单',
        body: '右下角的 + 是物品页的新增入口。点一下它。',
        target: TutorialTarget.itemsAddButton,
        advanceOn: TutorialSignal.itemEditorOpened,
        waitLabel: '点击右下角的 +',
      ),
      TutorialStep(
        id: 'itemsName',
        title: '写下物品名称',
        body: '点名称输入框，写一件你家里真有的东西，例如「充电线」。填好后可直接点右上角「保存」，也可点下方继续。名称是唯一必填项。',
        target: TutorialTarget.itemEditorNameField,
        observeSignal: TutorialSignal.itemNameChanged,
        primaryLabel: '名称填好了',
      ),
      TutorialStep(
        id: 'itemsSave',
        title: '把物品保存下来',
        body: '其他字段都可以留空，以后再补充。现在点右上角的「保存」。',
        target: TutorialTarget.itemEditorSaveButton,
        advanceOn: TutorialSignal.itemCreated,
        waitLabel: '点击右上角「保存」',
      ),
      TutorialStep(
        id: 'itemsLongPress',
        title: '长按或点击刚才录入的物品',
        body: '保存成功，它已经出现在列表里了。长按会打开单条物品菜单；直接用鼠标点这一行，则会立即进入重命名。',
        target: TutorialTarget.itemRow,
        advanceOn: TutorialSignal.itemActionsOpened,
        waitLabel: '长按或点击物品行',
      ),
      TutorialStep(
        id: 'itemsRenameAction',
        title: '从长按菜单选择「重命名」',
        body: '长按菜单可以直接改名、进入多选或删除。现在点「重命名」，不用进入整张编辑表单。',
        target: TutorialTarget.itemActionRename,
        advanceOn: TutorialSignal.itemRenameDialogOpened,
        waitLabel: '点击「重命名」',
      ),
      TutorialStep(
        id: 'itemsRenameField',
        title: '输入一个更容易认出的新名称',
        body: '改成你下次一眼就能找到的名字。输入后可直接点对话框里的「确定」，也可点下方继续按钮。',
        target: TutorialTarget.dialogTextField,
        observeSignal: TutorialSignal.itemRenameTextChanged,
        primaryLabel: '新名称填好了',
      ),
      TutorialStep(
        id: 'itemsRenameConfirm',
        title: '确认重命名',
        body: '点对话框里的确认按钮。物品仍保留原来的分类、位置、标签等信息，只改变名称。',
        target: TutorialTarget.dialogConfirmButton,
        advanceOn: TutorialSignal.itemRenamed,
        waitLabel: '点击「确定」保存新名称',
      ),
      TutorialStep(
        id: 'itemsSecondAdd',
        title: '再录入一件，凑齐多选素材',
        body: '只有一件物品时无法真正体验多选。再点右下角的 +，录入另一件你家里有的东西。',
        target: TutorialTarget.itemsAddButton,
        advanceOn: TutorialSignal.itemEditorOpened,
        waitLabel: '点击右下角的 +',
      ),
      TutorialStep(
        id: 'itemsSecondName',
        title: '写下第二件物品的名称',
        body: '例如第一件是「充电线」，第二件可以写「鼠标」。填好后可直接点右上角「保存」，它们之后会一起被批量改成「借出」。',
        target: TutorialTarget.itemEditorNameField,
        observeSignal: TutorialSignal.itemNameChanged,
        primaryLabel: '名称填好了',
      ),
      TutorialStep(
        id: 'itemsSecondSave',
        title: '保存第二件物品',
        body: '点右上角的「保存」。回到列表后，你就能同时勾选刚才录入的两件物品。',
        target: TutorialTarget.itemEditorSaveButton,
        advanceOn: TutorialSignal.itemCreated,
        waitLabel: '点击右上角「保存」',
      ),
      TutorialStep(
        id: 'itemsEnterMulti',
        title: '进入多选模式',
        body: '两件物品都准备好了。点右上角的 ☑ 多选按钮，开始批量处理。',
        target: TutorialTarget.itemsMultiSelectButton,
        advanceOn: TutorialSignal.itemsSelectModeEntered,
        waitLabel: '点击右上角的 ☑',
      ),
      TutorialStep(
        id: 'itemsChoose',
        title: '同时勾选两件物品',
        body: '所有可见物品行都已亮起。逐个点刚才录入的两件物品；顶部会实时显示已选数量，选满 2 件后继续。',
        target: TutorialTarget.itemRow,
        observeSignal: TutorialSignal.itemSelectionChanged,
        observeMinimumCount: 2,
        primaryLabel: '选好了，继续',
      ),
      TutorialStep(
        id: 'itemsBulkStatus',
        title: '打开批量操作栏',
        body: '选中物品后，顶部旗帜、文件夹和垃圾桶会变为可用。点旗帜，可以一次修改所有选中物品的状态。',
        target: TutorialTarget.itemsBulkStatusButton,
        advanceOn: TutorialSignal.itemsStatusDialogOpened,
        waitLabel: '点击顶部的旗帜图标',
      ),
      TutorialStep(
        id: 'itemsPickStatus',
        title: '选一个状态完成批量修改',
        body: '以箭头指向的「借出」为例。点下去后，选中的物品会一起更新状态，并自动退出多选模式。',
        target: TutorialTarget.statusOption,
        advanceOn: TutorialSignal.itemsStatusApplied,
        waitLabel: '点击箭头指向的状态',
      ),
    ],
  ),
  TutorialTrack(
    id: TutorialTrackId.locations,
    title: '位置的新增、长按与多选',
    subtitle: '亲手在位置树里建一个位置并整理它',
    icon: Icons.account_tree_outlined,
    color: Color(0xFF1E88E5),
    homeTab: 1,
    duration: '约 2 分钟',
    steps: [
      TutorialStep(
        id: kLocationsTrackId,
        title: '动手搭一个位置',
        body: '位置像文件夹，可以按「家 → 书房 → 抽屉」逐层细分。我们先新增一个顶层位置，再长按它改名并体验多选。',
        primaryLabel: '开始搭建',
      ),
      TutorialStep(
        id: 'locationsAdd',
        title: '新增一个位置',
        body: '点右下角的 +。以后点已有的位置行，还能在它下面新增子位置。',
        target: TutorialTarget.locationsAddButton,
        advanceOn: TutorialSignal.locationAddDialogOpened,
        waitLabel: '点击右下角的 +',
      ),
      TutorialStep(
        id: 'locationsAddName',
        title: '给位置起个名字',
        body: '输入真实使用的位置名，例如「家」「书桌」或「收纳箱」。填好后可直接点「确定」提交。',
        target: TutorialTarget.dialogTextField,
        observeSignal: TutorialSignal.locationAddTextChanged,
        primaryLabel: '名称填好了',
      ),
      TutorialStep(
        id: 'locationsAddConfirm',
        title: '创建这个位置',
        body: '点确认后，新位置会出现在位置树里。',
        target: TutorialTarget.dialogConfirmButton,
        advanceOn: TutorialSignal.locationCreated,
        waitLabel: '点击「确定」创建位置',
      ),
      TutorialStep(
        id: 'locationsLongPress',
        title: '长按刚创建的位置',
        body: '长按一个位置，可以新增子位置、查看其中物品、重命名或删除。先长按这一行。',
        target: TutorialTarget.locationRow,
        advanceOn: TutorialSignal.locationActionsOpened,
        waitLabel: '按住位置行约半秒',
      ),
      TutorialStep(
        id: 'locationsRenameAction',
        title: '选择「重命名」',
        body: '在长按菜单里点「重命名」。',
        target: TutorialTarget.locationActionRename,
        advanceOn: TutorialSignal.locationRenameDialogOpened,
        waitLabel: '点击「重命名」',
      ),
      TutorialStep(
        id: 'locationsRenameField',
        title: '换一个更清楚的位置名',
        body: '输入新名称后可直接点「确定」，也可点下方继续按钮。',
        target: TutorialTarget.dialogTextField,
        observeSignal: TutorialSignal.locationRenameTextChanged,
        primaryLabel: '新名称填好了',
      ),
      TutorialStep(
        id: 'locationsRenameConfirm',
        title: '保存位置的新名称',
        body: '点确认。位置下面的子位置和其中的物品会继续保留在它下面。',
        target: TutorialTarget.dialogConfirmButton,
        advanceOn: TutorialSignal.locationRenamed,
        waitLabel: '点击「确定」重命名',
      ),
      TutorialStep(
        id: 'locationsEnterMulti',
        title: '体验位置多选',
        body: '点右上角的 ☑。位置也支持一次选中多个，再统一移动或删除。',
        target: TutorialTarget.locationsMultiSelectButton,
        advanceOn: TutorialSignal.locationsSelectModeEntered,
        waitLabel: '点击右上角的 ☑',
      ),
      TutorialStep(
        id: 'locationsChoose',
        title: '勾选一个位置',
        body: '点位置左侧的复选框。选中后，顶部会出现移动和删除按钮。',
        target: TutorialTarget.locationRow,
        observeSignal: TutorialSignal.locationSelectionChanged,
        observeMinimumCount: 1,
        primaryLabel: '选好了，继续',
      ),
      TutorialStep(
        id: 'locationsToolbar',
        title: '认识批量工具栏',
        body: '多选时，顶部「移动到…」可批量换父位置，「删除选中」可批量删除；左上角 ✕ 用来取消。本课不会替你删除数据。',
        primaryLabel: '知道了，去退出',
      ),
      TutorialStep(
        id: 'locationsExitSelect',
        title: '退出多选模式',
        body: '点左上角的 ✕，回到正常的树形浏览。',
        target: TutorialTarget.locationsExitSelectButton,
        advanceOn: TutorialSignal.locationsSelectModeExited,
        waitLabel: '点击左上角的 ✕',
      ),
    ],
  ),
  TutorialTrack(
    id: TutorialTrackId.suggest,
    title: '用联想快速录入',
    subtitle: '输入关键词，从候选词创建一件物品',
    icon: Icons.auto_awesome_outlined,
    color: Color(0xFF8E24AA),
    homeTab: 2,
    duration: '约 1 分钟',
    steps: [
      TutorialStep(
        id: kSuggestTrackId,
        title: '少打字，从词库开始',
        body: '联想页会边输入边推荐词条。跟着箭头输入「灯」（或其他物品名），再点一条没有绿色勾的候选词。',
        primaryLabel: '开始联想',
      ),
      TutorialStep(
        id: 'suggestType',
        title: '在搜索框里输入「灯」',
        body: '输入后会同时出现已有物品与词库候选。这里只输入关键词。',
        target: TutorialTarget.suggestSearchField,
        advanceOn: TutorialSignal.suggestionResultsShown,
        waitLabel: '点搜索框并输入关键词',
        nextId: 'suggestPick',
      ),
      TutorialStep(
        id: 'suggestPick',
        title: '点一条候选词',
        body: '橙色竖线、加号图标的词条还没录入，点它会弹出创建确认。若箭头落在「创建」按钮上，也可以直接新建。',
        target: TutorialTarget.suggestResult,
        advanceOn: TutorialSignal.suggestionCreateDialogOpened,
        waitLabel: '点击被框出的候选词',
        nextId: 'suggestConfirm',
      ),
      TutorialStep(
        id: 'suggestPickRecorded',
        title: '这一条已经录入过',
        body: '绿色勾表示词库已有对应物品。点「再创建一个」，仍然可以新增一件同名物品。',
        target: TutorialTarget.suggestCreateAnother,
        advanceOn: TutorialSignal.suggestionCreateDialogOpened,
        waitLabel: '点击「再创建一个」',
        nextId: 'suggestConfirm',
      ),
      TutorialStep(
        id: 'suggestConfirm',
        title: '确认创建物品',
        body: '名称已经由候选词预填好，可以保持原样。点「创建」，物品和词库的关联会一起建立。',
        target: TutorialTarget.dialogConfirmButton,
        advanceOn: TutorialSignal.suggestionItemCreated,
        waitLabel: '点击对话框里的「创建」',
        finishHere: true,
      ),
      TutorialStep(
        id: 'suggestDirectSave',
        title: '保存预填名称的物品',
        body: '这次没有可点选的候选词，所以应用打开了新建表单，并自动预填了你刚才的关键词。点右上角「保存」即可。',
        target: TutorialTarget.itemEditorSaveButton,
        advanceOn: TutorialSignal.itemCreated,
        waitLabel: '点击右上角「保存」',
        finishHere: true,
      ),
    ],
  ),
  TutorialTrack(
    id: TutorialTrackId.insights,
    title: '刷新并读懂统计页',
    subtitle: '亲手刷新数据，再认识各个图表区',
    icon: Icons.bar_chart_outlined,
    color: Color(0xFF5E35B1),
    homeTab: 3,
    duration: '约 30 秒',
    steps: [
      TutorialStep(
        id: kInsightsTrackId,
        title: '让统计反映最新数据',
        body: '统计页的手动刷新入口在右上角。点一下等待数据重新汇总。',
        target: TutorialTarget.statsRefreshButton,
        advanceOn: TutorialSignal.statsRefreshed,
        waitLabel: '点击右上角的刷新按钮',
      ),
      TutorialStep(
        id: 'insightsExplore',
        title: '这些数字分别看什么',
        body: '顶部总览看物品数、总价值、借出与到期；往下依次是分类、状态、价值趋势、位置、标签和到期清单。下拉页面还能浏览全部区块，图表会随真实物品自动变化。',
        target: TutorialTarget.statsOverview,
        primaryLabel: '看懂了，完成',
      ),
    ],
  ),
  TutorialTrack(
    id: TutorialTrackId.settings,
    title: '在设置里换外观',
    subtitle: '亲手打开外观面板，并认识其余设置',
    icon: Icons.tune_outlined,
    color: Color(0xFFEF6C00),
    homeTab: 4,
    duration: '约 30 秒',
    steps: [
      TutorialStep(
        id: kSettingsTrackId,
        title: '先找到「外观」',
        body: '设置页把说明、个性化、数据管理和备份放在同一处。现在先点「外观」。',
        target: TutorialTarget.settingsAppearanceTile,
        advanceOn: TutorialSignal.settingsAppearanceOpened,
        waitLabel: '点击「外观」这一行',
      ),
      TutorialStep(
        id: 'settingsPickTheme',
        title: '选一次主题模式',
        body: '这里可切换跟随系统、浅色或深色；旁边的「皮肤」会独立改变色调。点箭头指向的「跟随系统」完成本次体验。',
        target: TutorialTarget.settingsThemeSystemOption,
        advanceOn: TutorialSignal.settingsThemeApplied,
        waitLabel: '点击「跟随系统」',
      ),
      TutorialStep(
        id: 'settingsExplore',
        title: '设置页还能做什么',
        body: '「皮肤」换主色，「学习提醒」控制新物品加入词库的询问；下方的卡片可管理分类、状态、标签，以及远程访问、导出和恢复。随时回到「新手指引」重玩任意互动章节。',
        primaryLabel: '全部了解，完成',
      ),
    ],
  ),
];

TutorialTrack tutorialTrackById(TutorialTrackId id) =>
    tutorialTracks.firstWhere((track) => track.id == id);

TutorialTrack tutorialTrackByName(String name) =>
    tutorialTracks.firstWhere((track) => track.id.name == name);
