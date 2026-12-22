/// 模块：app / widgets
/// 职责：把互动教程覆盖在真实页面之上，并绘制移动箭头、高亮挖空和任务卡。
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../core/tutorial/tutorial_anchors.dart';
import '../../core/tutorial/tutorial_controller.dart';
import '../../core/tutorial/tutorial_models.dart';

/// 页面内容与底部停靠栏之间留给箭头和呼吸光圈的缓冲带。
const double _kTutorialDockGap = 24;

/// 放在 MaterialApp.builder 的最外层，保证引导层能覆盖新推入的路由与弹窗。
class TutorialOverlayHost extends StatefulWidget {
  final Widget child;

  const TutorialOverlayHost({super.key, required this.child});

  @override
  State<TutorialOverlayHost> createState() => _TutorialOverlayHostState();
}

class _TutorialOverlayHostState extends State<TutorialOverlayHost>
    with SingleTickerProviderStateMixin {
  final TutorialController _controller = TutorialController.instance;
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _controller.addListener(_onTutorialChanged);
    if (_controller.isVisible) _pulse.repeat();
  }

  @override
  void dispose() {
    _controller.removeListener(_onTutorialChanged);
    _pulse.dispose();
    super.dispose();
  }

  void _onTutorialChanged() {
    if (!mounted) return;
    if (_controller.isVisible) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else if (_pulse.isAnimating) {
      _pulse.stop();
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final track = _controller.track;
        if (track == null) return widget.child;

        if (_controller.isFinished) {
          return Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              _TutorialFinishCard(track: track),
            ],
          );
        }

        final step = _controller.currentStep!;
        final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
        final dockHeight = _estimateTutorialDockHeight(context, track, step);
        final reservedBottom = dockHeight + bottomInset + _kTutorialDockGap;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 引导期给底部停靠栏让出真实布局空间，页面与弹窗都不会被卡片遮住。
            Positioned.fill(bottom: reservedBottom, child: widget.child),
            _TutorialLayer(
              controller: _controller,
              track: track,
              step: step,
              pulse: _pulse.value,
              dockHeight: dockHeight,
              dockBottomInset: bottomInset,
            ),
          ],
        );
      },
    );
  }
}

class _TutorialLayer extends StatelessWidget {
  final TutorialController controller;
  final TutorialTrack track;
  final TutorialStep step;
  final double pulse;
  final double dockHeight;
  final double dockBottomInset;

  const _TutorialLayer({
    required this.controller,
    required this.track,
    required this.step,
    required this.pulse,
    required this.dockHeight,
    required this.dockBottomInset,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final dockTop = math.max(
          0.0,
          size.height - dockBottomInset - dockHeight,
        );
        final appBottom = math.max(0.0, dockTop - _kTutorialDockGap);
        final contentRect = Rect.fromLTWH(0, 0, size.width, appBottom);
        final dimRect = Rect.fromLTWH(0, 0, size.width, dockTop);

        final holes = _resolveInteractiveHoles(contentRect);
        final primaryHole = holes.isEmpty ? null : holes.first;
        final horizontal = _useHorizontalTutorialDock(context);
        final cardWidth = math.min(520.0, size.width - 24);
        final cardRect = Rect.fromLTWH(
          0,
          dockTop,
          size.width,
          math.max(0.0, size.height - dockBottomInset - dockTop),
        );

        return Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              child: CustomPaint(
                painter: _TutorialPainter(
                  holes: holes,
                  cardRect: cardRect,
                  accent: track.color,
                  pulse: pulse,
                  showArrow: primaryHole != null,
                  appRect: dimRect,
                  docked: true,
                ),
              ),
            ),
            // 只让一个或多个挖空区域接收指针；组选步骤会开放所有可见行。
            Positioned.fill(child: _TutorialHitMask(holes: holes)),
            Positioned(
              left: 0,
              right: 0,
              bottom: dockBottomInset,
              height: dockHeight,
              child: const _DockBackdrop(),
            ),
            Positioned(
              left: horizontal ? 0 : (size.width - cardWidth) / 2,
              top: dockTop + (horizontal ? 0 : 4),
              width: horizontal ? size.width : cardWidth,
              height: horizontal ? dockHeight : null,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('${track.id.name}_${step.id}'),
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, child) => Opacity(
                    opacity: value,
                    child: Transform.translate(
                      offset: Offset(0, 8 * (1 - value)),
                      child: child,
                    ),
                  ),
                  child: horizontal
                      ? _TutorialDockCard(
                          controller: controller,
                          track: track,
                          step: step,
                          pulse: pulse,
                        )
                      : _TutorialCard(
                          controller: controller,
                          track: track,
                          step: step,
                          pulse: pulse,
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  List<Rect> _resolveInteractiveHoles(Rect screen) {
    final result = <Rect>[];
    final primaryKey = _keyForTarget(step.target);
    if (primaryKey != null) {
      final rect = _rectForKey(primaryKey, screen);
      if (rect != null) {
        final hole = rect.inflate(7).intersect(screen);
        if (hole.width > 0 && hole.height > 0) result.add(hole);
      }
    }

    // 多选不是只勾固定的一行：物品页和位置页在“选择”步骤开放当前可见的所有行。
    final Iterable<GlobalKey>? groupKeys = switch (step.id) {
      'itemsChoose' => TutorialAnchors.itemRowKeys,
      'locationsChoose' => TutorialAnchors.locationRowKeys,
      _ => null,
    };
    if (groupKeys != null) {
      for (final key in groupKeys) {
        _appendHole(result, key, screen);
      }
    }

    // 输入步骤同时放行真实表单的提交按钮：用户填完即可直接保存/确定。
    final submitKeys = switch (step.id) {
      'itemsName' ||
      'itemsSecondName' => <GlobalKey>[TutorialAnchors.itemEditorSaveButton],
      'itemsRenameField' || 'locationsAddName' || 'locationsRenameField' =>
        <GlobalKey>[TutorialAnchors.dialogConfirmButton],
      _ => const <GlobalKey>[],
    };
    for (final key in submitKeys) {
      _appendHole(result, key, screen);
    }
    return result;
  }

  void _appendHole(List<Rect> result, GlobalKey key, Rect screen) {
    final rect = _rectForKey(key, screen);
    if (rect == null) return;
    final hole = rect.inflate(7).intersect(screen);
    if (hole.width <= 0 || hole.height <= 0) return;
    if (!result.any((existing) => existing == hole)) result.add(hole);
  }

  GlobalKey? _keyForTarget(TutorialTarget? target) {
    if (target == null) return null;
    if (target == TutorialTarget.itemRow) {
      final id = controller.targetItemId;
      return id == null ? null : TutorialAnchors.itemRowKey(id);
    }
    if (target == TutorialTarget.locationRow) {
      final id = controller.targetLocationId;
      return id == null ? null : TutorialAnchors.locationRowKey(id);
    }
    return TutorialAnchors.keyFor(target);
  }

  Rect? _rectForKey(GlobalKey key, Rect screen) {
    final targetContext = key.currentContext;
    if (targetContext == null) return null;
    final box = targetContext.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (rect.width <= 0 || rect.height <= 0) return null;
    if (!rect.overlaps(screen)) return null;
    return rect;
  }
}

bool _useHorizontalTutorialDock(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 700;

double _tutorialTextHeight(
  BuildContext context,
  String text,
  TextStyle style,
  double maxWidth,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: null,
  )..layout(maxWidth: maxWidth);
  return painter.height;
}

double _tutorialFooterWidth(double screenWidth) =>
    math.min(270.0, math.max(210.0, screenWidth * 0.25));

double _estimateTutorialDockHeight(
  BuildContext context,
  TutorialTrack track,
  TutorialStep step,
) {
  final screenWidth = MediaQuery.sizeOf(context).width;
  if (!_useHorizontalTutorialDock(context)) {
    final cardWidth = math.min(520.0, screenWidth - 24);
    const padding = 18.0;
    final innerWidth = cardWidth - padding * 2;
    final titleHeight = _tutorialTextHeight(
      context,
      step.title,
      const TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w700),
      innerWidth,
    );
    final bodyHeight = _tutorialTextHeight(
      context,
      step.body,
      const TextStyle(fontSize: 13.5, height: 1.55),
      innerWidth,
    );
    return padding * 2 + 30 + 8 + titleHeight + 8 + bodyHeight + 16 + 42 + 6;
  }

  final footerWidth = _tutorialFooterWidth(screenWidth);
  final textWidth = screenWidth - 38 - 44 - 14 - 20 - footerWidth + 0.0;
  final titleHeight = _tutorialTextHeight(
    context,
    step.title,
    const TextStyle(fontSize: 16, height: 1.2, fontWeight: FontWeight.w700),
    math.max(120, textWidth),
  );
  final bodyHeight = _tutorialTextHeight(
    context,
    step.body,
    const TextStyle(fontSize: 13, height: 1.48),
    math.max(120, textWidth),
  );
  return math.max(116, 20 + 30 + 2 + titleHeight + 3 + bodyHeight + 1);
}

class _DockBackdrop extends StatelessWidget {
  const _DockBackdrop();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.surfaceContainerLow,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );
  }
}

/// 宽窗口使用的横向底部停靠栏。它占用独立布局空间，不覆盖表单或弹窗。
class _TutorialDockCard extends StatelessWidget {
  final TutorialController controller;
  final TutorialTrack track;
  final TutorialStep step;
  final double pulse;

  const _TutorialDockCard({
    required this.controller,
    required this.track,
    required this.step,
    required this.pulse,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = track.color;
    final footerWidth = _tutorialFooterWidth(MediaQuery.sizeOf(context).width);

    return Material(
      color: scheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 18, 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.13),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(track.icon, color: accent, size: 23),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                      Text(
                        '${controller.currentIndex + 1} / ${track.steps.length}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 4),
                      SizedBox(
                        width: 30,
                        height: 30,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          onPressed: controller.dismiss,
                          icon: const Icon(
                            Icons.close,
                            size: 18,
                            semanticLabel: '退出互动指引',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    step.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    step.body,
                    style: const TextStyle(fontSize: 13, height: 1.48),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            SizedBox(width: footerWidth, child: _buildActions(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext context) {
    if (step.advanceOn != null) {
      final wave = (math.sin(pulse * math.pi * 2) + 1) / 2;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: track.color.withValues(alpha: 0.12 + 0.08 * wave),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.touch_app_rounded,
                  size: 16,
                  color: track.color,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  step.waitLabel,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: track.color,
                  ),
                ),
              ),
            ],
          ),
          TextButton(
            onPressed: controller.skipCurrent,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('跳过此步'),
          ),
        ],
      );
    }

    if (step.observeSignal != null) {
      final ready = controller.canContinueManually;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            ready ? '已记录，可以继续' : '等待你的操作…',
            style: TextStyle(
              fontSize: 12,
              color: ready ? track.color : Theme.of(context).disabledColor,
              fontWeight: ready ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: ready ? controller.next : null,
            style: FilledButton.styleFrom(backgroundColor: track.color),
            child: Text(step.primaryLabel),
          ),
        ],
      );
    }

    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton.icon(
        onPressed: controller.next,
        style: FilledButton.styleFrom(backgroundColor: track.color),
        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        label: Text(step.primaryLabel),
      ),
    );
  }
}

class _TutorialCard extends StatelessWidget {
  final TutorialController controller;
  final TutorialTrack track;
  final TutorialStep step;
  final double pulse;

  const _TutorialCard({
    required this.controller,
    required this.track,
    required this.step,
    required this.pulse,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = track.steps.length;
    final current = controller.currentIndex + 1;
    final accent = track.color;

    return Material(
      color: scheme.surface,
      elevation: 16,
      shadowColor: Colors.black54,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: accent.withValues(alpha: 0.45), width: 1.2),
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(track.icon, size: 17, color: accent),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                ),
                Text(
                  '$current / $total',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 2),
                SizedBox(
                  width: 30,
                  height: 30,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    onPressed: controller.dismiss,
                    icon: const Icon(
                      Icons.close,
                      size: 18,
                      semanticLabel: '退出互动指引',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              step.title,
              style: const TextStyle(
                fontSize: 18,
                height: 1.25,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              step.body,
              style: const TextStyle(fontSize: 13.5, height: 1.55),
            ),
            const SizedBox(height: 16),
            _buildFooter(context),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter(BuildContext context) {
    if (step.advanceOn != null) {
      final t = (math.sin(pulse * math.pi * 2) + 1) / 2;
      return Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: track.color.withValues(alpha: 0.12 + 0.08 * t),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.touch_app_rounded,
                    size: 16,
                    color: track.color,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    step.waitLabel,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: track.color,
                    ),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: controller.skipCurrent,
            child: const Text('跳过此步'),
          ),
        ],
      );
    }

    if (step.observeSignal != null) {
      final ready = controller.canContinueManually;
      return Row(
        children: [
          Expanded(
            child: Text(
              ready ? '已记录，可以继续' : '等待你的操作…',
              style: TextStyle(
                fontSize: 12,
                color: ready ? track.color : Theme.of(context).disabledColor,
                fontWeight: ready ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: ready ? controller.next : null,
            style: FilledButton.styleFrom(backgroundColor: track.color),
            child: Text(step.primaryLabel),
          ),
        ],
      );
    }

    return Align(
      alignment: Alignment.centerRight,
      child: FilledButton.icon(
        onPressed: controller.next,
        style: FilledButton.styleFrom(backgroundColor: track.color),
        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        label: Text(step.primaryLabel),
      ),
    );
  }
}

/// 引导层的单块命中遮罩：挖空区域放行，其余位置由本节点吸收。
class _TutorialHitMask extends LeafRenderObjectWidget {
  final List<Rect> holes;

  const _TutorialHitMask({required this.holes});

  @override
  _RenderTutorialHitMask createRenderObject(BuildContext context) =>
      _RenderTutorialHitMask(holes);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderTutorialHitMask renderObject,
  ) {
    renderObject.holes = holes;
  }
}

class _RenderTutorialHitMask extends RenderBox {
  List<Rect> holes;

  _RenderTutorialHitMask(this.holes);

  @override
  void performLayout() {
    size = constraints.biggest;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (holes.any((rect) => rect.contains(position))) {
      // 返回 false 让事件继续向下寻找真实按钮或文本框。
      return false;
    }
    result.add(BoxHitTestEntry(this, position));
    return true;
  }

  @override
  void paint(PaintingContext context, Offset offset) {}
}

class _TutorialPainter extends CustomPainter {
  final List<Rect> holes;
  final Rect cardRect;
  final Color accent;
  final double pulse;
  final bool showArrow;
  final Rect appRect;
  final bool docked;

  _TutorialPainter({
    required this.holes,
    required this.cardRect,
    required this.accent,
    required this.pulse,
    required this.showArrow,
    required this.appRect,
    required this.docked,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(appRect, Paint());
    canvas.drawRect(appRect, Paint()..color = const Color(0xBC090D14));
    for (final hole in holes) {
      final rrect = RRect.fromRectAndRadius(hole, Radius.circular(16));
      canvas.drawRRect(rrect, Paint()..blendMode = BlendMode.clear);
    }
    canvas.restore();

    if (holes.isEmpty) return;
    final wave = (math.sin(pulse * math.pi * 2) + 1) / 2;
    for (var index = 0; index < holes.length; index++) {
      final rrect = RRect.fromRectAndRadius(holes[index], Radius.circular(16));
      final isPrimary = index == 0;
      // 两圈向外呼吸的光环。
      for (var i = 0; i < 2; i++) {
        final t = (pulse + i * 0.5) % 1.0;
        canvas.drawRRect(
          rrect.inflate(2 + t * 9),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = accent.withValues(alpha: (1 - t) * 0.44),
        );
      }
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isPrimary ? 2.4 + wave * 0.8 : 2.0
          ..color = accent.withValues(alpha: isPrimary ? 0.95 : 0.72),
      );
      canvas.drawRRect(
        rrect.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: isPrimary ? 0.78 : 0.5),
      );
    }

    if (showArrow) _paintArrow(canvas, holes.first, wave);
  }

  void _paintArrow(Canvas canvas, Rect target, double wave) {
    if (cardRect.overlaps(target)) return;
    final start = docked
        ? Offset(
            target.center.dx.clamp(cardRect.left + 28, cardRect.right - 28),
            cardRect.top,
          )
        : _boundaryPoint(cardRect, target.center);
    final end = _boundaryPoint(target, start);
    final delta = end - start;
    final length = delta.distance;
    if (length < 14) return;

    final normal = Offset(-delta.dy, delta.dx) / length;
    final bend =
        (delta.dx.abs() > 30 ? 16.0 : 8.0) * (start.dy >= end.dy ? 1 : -1);
    final control = Offset.lerp(start, end, 0.48)! + normal * bend;
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(control.dx, control.dy, end.dx, end.dy);

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 8
        ..color = Colors.black.withValues(alpha: 0.42),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.6
        ..color = accent.withValues(alpha: 0.98),
    );

    // 沿箭头方向奔流的亮色短划，让视线自然地被带向目标。
    for (final metric in path.computeMetrics()) {
      final offset = (pulse * 24) % 24;
      for (double d = offset - 24; d < metric.length; d += 24) {
        final a = math.max(0.0, d);
        final b = math.min(metric.length, d + 10);
        if (b <= a) continue;
        canvas.drawPath(
          metric.extractPath(a, b),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 3.2
            ..color = Colors.white.withValues(alpha: 0.96),
        );
      }
    }

    final metric = path.computeMetrics().first;
    final tangent = metric.getTangentForOffset(metric.length)!;
    final direction = tangent.vector;
    final perpendicular = Offset(-direction.dy, direction.dx);
    final tip = end + direction * (1.5 + wave * 2.2);
    final base = tip - direction * 16;
    final arrow = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo((base + perpendicular * 8.5).dx, (base + perpendicular * 8.5).dy)
      ..lineTo((base - perpendicular * 8.5).dx, (base - perpendicular * 8.5).dy)
      ..close();

    canvas.drawPath(
      arrow.shift(const Offset(1.5, 2)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(arrow, Paint()..color = accent);
    canvas.drawPath(
      arrow,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  /// 从矩形中心朝 [toward] 方向，求与矩形边框的交点。
  Offset _boundaryPoint(Rect rect, Offset toward) {
    final center = rect.center;
    final dx = toward.dx - center.dx;
    final dy = toward.dy - center.dy;
    if (dx.abs() < 0.001 && dy.abs() < 0.001) return center;
    final sx = dx.abs() < 0.001 ? double.infinity : (rect.width / 2) / dx.abs();
    final sy = dy.abs() < 0.001
        ? double.infinity
        : (rect.height / 2) / dy.abs();
    final scale = math.min(sx, sy);
    return center + Offset(dx * scale, dy * scale);
  }

  @override
  bool shouldRepaint(covariant _TutorialPainter oldDelegate) {
    return !listEquals(oldDelegate.holes, holes) ||
        oldDelegate.cardRect != cardRect ||
        oldDelegate.accent != accent ||
        oldDelegate.pulse != pulse ||
        oldDelegate.showArrow != showArrow ||
        oldDelegate.appRect != appRect ||
        oldDelegate.docked != docked;
  }
}

class _TutorialFinishCard extends StatelessWidget {
  final TutorialTrack track;

  const _TutorialFinishCard({required this.track});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: ColoredBox(color: Colors.black.withValues(alpha: 0.72)),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Material(
              color: scheme.surface,
              elevation: 18,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 26, 24, 22),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0.6, end: 1),
                        duration: const Duration(milliseconds: 420),
                        curve: Curves.elasticOut,
                        builder: (_, value, child) =>
                            Transform.scale(scale: value, child: child),
                        child: Container(
                          width: 76,
                          height: 76,
                          decoration: BoxDecoration(
                            color: track.color.withValues(alpha: 0.13),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.celebration_rounded,
                            size: 40,
                            color: track.color,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        '这一章完成了！',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '你已经亲手完成「${track.title}」。以后随时可以在 设置 → 新手指引 里重练。',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 13.5, height: 1.55),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: TutorialController.instance.dismiss,
                          style: FilledButton.styleFrom(
                            backgroundColor: track.color,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                          ),
                          icon: const Icon(Icons.check_rounded, size: 18),
                          label: const Text('带着成果回到应用'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
