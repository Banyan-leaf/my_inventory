import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/core/tutorial/tutorial_models.dart';

void main() {
  test('互动新手营覆盖五个主页面，每个章节都有可完成步骤', () {
    expect(tutorialTracks, hasLength(5));
    expect(tutorialTracks.map((track) => track.homeTab).toSet(), {
      0,
      1,
      2,
      3,
      4,
    });
    for (final track in tutorialTracks) {
      expect(track.steps, isNotEmpty, reason: track.title);
      expect(
        track.steps.any((step) => step.isActionStep),
        isTrue,
        reason: '${track.title} 应至少包含一次真实的动手操作',
      );
      expect(
        track.steps.map((step) => step.id).toSet().length,
        track.steps.length,
        reason: '${track.title} 的步骤 id 必须唯一',
      );
    }
  });
}
