// 回归测试：位置选择对话框的"根级选项"与"取消"必须能区分。
//
// 背景：showDialog 被遮罩/返回键关闭时也是 null，早期实现直接
// `v ?? kMoveCancelled`，导致"移到根目录/未分类"被当成取消，永远不生效。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/app/pages/widgets/move_target_dialog.dart';
import 'package:my_inventory/modules/location/domain/ports/location_port.dart';

void main() {
  Future<({int? result, bool done})> openDialog(
    WidgetTester tester, {
    required String rootLabel,
    required Future<void> Function(WidgetTester) dismiss,
  }) async {
    int? result;
    var done = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showMoveTargetDialog(
                    ctx,
                    roots: const <LocationNode>[],
                    excludeIds: const {},
                    title: '移动 2 件物品到…',
                    rootLabel: rootLabel,
                  );
                  done = true;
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
    await dismiss(tester);
    await tester.pumpAndSettle();
    return (result: result, done: done);
  }

  testWidgets('物品移动：移到未分类返回 null（不是取消）', (tester) async {
    final r = await openDialog(
      tester,
      rootLabel: '移到未分类',
      dismiss: (t) async {
        expect(find.text('移到未分类'), findsOneWidget);
        await t.tap(find.text('移到未分类'));
      },
    );
    expect(r.done, isTrue);
    expect(r.result, isNull);
    expect(r.result, isNot(kMoveCancelled));
  });

  testWidgets('位置移动：默认仍显示移到根目录，且返回 null', (tester) async {
    final r = await openDialog(
      tester,
      rootLabel: '移到根目录',
      dismiss: (t) async {
        expect(find.text('移到根目录'), findsOneWidget);
        await t.tap(find.text('移到根目录'));
      },
    );
    expect(r.result, isNull);
    expect(r.result, isNot(kMoveCancelled));
  });

  testWidgets('点取消返回 kMoveCancelled', (tester) async {
    final r = await openDialog(
      tester,
      rootLabel: '移到未分类',
      dismiss: (t) async {
        await t.tap(find.text('取消'));
      },
    );
    expect(r.done, isTrue);
    expect(r.result, kMoveCancelled);
  });
}
