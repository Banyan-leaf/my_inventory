/// 模块：core / tutorial
/// 职责：互动新手营的运行时状态机。
///
/// 页面只上报真实发生过的操作，控制器决定是否推进、分支或完成。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tutorial_models.dart';

/// 首次启动询问与章节完成进度的持久化。
class TutorialProgress {
  TutorialProgress._();

  static const String _promptedKey = 'interactive_tutorial_v1_prompted';
  static const String _completedPrefix = 'interactive_tutorial_v1_completed_';

  /// 首次启动时返回 true；之后始终返回 false。
  ///
  /// 在真正启动课程前调用，用户即使中途退出也不会每次启动都被打断。
  static Future<bool> claimFirstRun() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_promptedKey) ?? false) return false;
    await prefs.setBool(_promptedKey, true);
    return true;
  }

  static Future<void> markCompleted(TutorialTrackId id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_completedPrefix${id.name}', true);
  }

  static Future<Set<String>> completedTrackNames() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final track in tutorialTracks)
        if (prefs.getBool('$_completedPrefix${track.id.name}') ?? false)
          track.id.name,
    };
  }
}

/// 全局唯一的互动教程控制器。
class TutorialController extends ChangeNotifier {
  TutorialController._();

  static final TutorialController instance = TutorialController._();

  TutorialStatus _status = TutorialStatus.idle;
  TutorialTrack? _track;
  int _index = 0;
  int? _requestedTab;

  TutorialSignal? _lastSignal;
  Object? _lastValue;
  int _observedCount = 0;

  int? _targetItemId;
  String? _targetItemName;
  int? _targetLocationId;

  TutorialStatus get status => _status;
  TutorialTrack? get track => _track;
  TutorialStatus get currentStatus => _status;
  bool get isRunning => _status == TutorialStatus.running;
  bool get isFinished => _status == TutorialStatus.finished;
  bool get isVisible => _status != TutorialStatus.idle;
  int get currentIndex => _index;
  int? get requestedTab => _requestedTab;
  TutorialStep? get currentStep {
    final t = _track;
    if (t == null || _index < 0 || _index >= t.steps.length) return null;
    return t.steps[_index];
  }

  String? get currentStepId => currentStep?.id;
  TutorialSignal? get lastSignal => _lastSignal;
  int get observedCount => _observedCount;
  int? get targetItemId => _targetItemId;
  String? get targetItemName => _targetItemName;
  int? get targetLocationId => _targetLocationId;

  /// 观察类步骤是否已经满足继续条件。
  bool get canContinueManually {
    final step = currentStep;
    if (!isRunning || step == null) return false;
    final observe = step.observeSignal;
    if (observe == null) return true;
    if (_lastSignal != observe) return false;
    if (step.observeMinimumCount > 0) {
      return _observedCount >= step.observeMinimumCount;
    }
    final value = _lastValue;
    return value is String && value.trim().isNotEmpty;
  }

  /// 从第一步（通常是开场白）开始一条课程。
  void start(TutorialTrackId id) {
    final nextTrack = tutorialTrackById(id);
    _track = nextTrack;
    _status = TutorialStatus.running;
    _index = 0;
    _requestedTab = nextTrack.homeTab;
    _lastSignal = null;
    _lastValue = null;
    _observedCount = 0;
    _targetItemId = null;
    _targetItemName = null;
    _targetLocationId = null;
    notifyListeners();
  }

  /// 主动退出，不记为完成。
  void dismiss() {
    if (_status == TutorialStatus.idle) return;
    _status = TutorialStatus.idle;
    _track = null;
    _requestedTab = null;
    _lastSignal = null;
    _lastValue = null;
    _observedCount = 0;
    notifyListeners();
  }

  /// 卡片主按钮。动作步骤只有在满足观察条件时才会推进。
  void next() {
    if (!isRunning) return;
    final step = currentStep;
    if (step == null) return;
    if (step.advanceOn != null) return;
    if (step.observeSignal != null && !canContinueManually) return;
    _advanceFrom(step);
  }

  /// 用户一时找不到控件时的退路，不要求完成当前动作。
  void skipCurrent() {
    if (!isRunning) return;
    final step = currentStep;
    if (step == null) return;
    _advanceFrom(step);
  }

  /// 跳到同一课程里的另一个步骤（用于取消后回到上一步）。
  void goToStep(String id) {
    final t = _track;
    if (!isRunning || t == null) return;
    final targetIndex = t.steps.indexWhere((step) => step.id == id);
    if (targetIndex < 0) return;
    _index = targetIndex;
    _resetObservation();
    notifyListeners();
  }

  /// 上报真实操作。只有当前步骤要求的信号才会推进。
  void signal(TutorialSignal signal, {Object? value, int? count}) {
    if (!isRunning) return;
    final step = currentStep;
    if (step == null) return;

    _lastSignal = signal;
    _lastValue = value;
    if (count != null) _observedCount = count;

    // 保存课程需要跟随的目标实体，供列表页挂上定位 Key。
    if (signal == TutorialSignal.itemCreated && value is int) {
      _targetItemId = value;
    } else if (signal == TutorialSignal.itemRenamed && value is String) {
      _targetItemName = value;
    } else if (signal == TutorialSignal.locationCreated && value is int) {
      _targetLocationId = value;
    }

    // 同一条课程可能因页面状态走不同路径，先处理分支跳转。
    if (signal == TutorialSignal.suggestionActionSheetOpened &&
        step.id == 'suggestPick') {
      goToStep('suggestPickRecorded');
      return;
    }
    if (signal == TutorialSignal.suggestionDirectEditorOpened &&
        step.id == 'suggestPick') {
      goToStep('suggestDirectSave');
      return;
    }

    // 用户可能直接在输入框按回车，而不是点卡片上的继续按钮。
    if (signal == TutorialSignal.itemRenamed && step.id == 'itemsRenameField') {
      goToStep('itemsSecondAdd');
      return;
    }
    // 输入名称后可直接点右上角「保存」，不必先点引导栏里的继续按钮。
    if (signal == TutorialSignal.itemCreated && step.id == 'itemsName') {
      goToStep('itemsLongPress');
      return;
    }
    if (signal == TutorialSignal.itemCreated && step.id == 'itemsSecondName') {
      goToStep('itemsEnterMulti');
      return;
    }
    if (signal == TutorialSignal.locationCreated &&
        step.id == 'locationsAddName') {
      goToStep('locationsLongPress');
      return;
    }
    if (signal == TutorialSignal.locationRenamed &&
        step.id == 'locationsRenameField') {
      goToStep('locationsEnterMulti');
      return;
    }

    if (step.advanceOn == signal) {
      _advanceFrom(step);
      return;
    }

    // 观察类信号只刷新界面（例如勾选数量变化），等待用户点继续。
    notifyListeners();
  }

  void _advanceFrom(TutorialStep step) {
    final t = _track;
    if (t == null) return;

    if (step.finishHere) {
      _finish();
      return;
    }

    final explicit = step.nextId;
    if (explicit != null) {
      final nextIndex = t.steps.indexWhere((item) => item.id == explicit);
      if (nextIndex >= 0) {
        _index = nextIndex;
        _resetObservation();
        notifyListeners();
        return;
      }
    }

    if (_index >= t.steps.length - 1) {
      _finish();
      return;
    }
    _index++;
    _resetObservation();
    notifyListeners();
  }

  void _finish() {
    final t = _track;
    if (t == null) return;
    _status = TutorialStatus.finished;
    _lastSignal = null;
    _lastValue = null;
    unawaited(TutorialProgress.markCompleted(t.id));
    notifyListeners();
  }

  void _resetObservation() {
    _lastSignal = null;
    _lastValue = null;
    _observedCount = 0;
  }
}
