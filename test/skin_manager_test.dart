import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_inventory/core/theme/skin_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('默认皮肤为天蓝色的琪露诺蓝，且小伞蓝已移除', () {
    expect(Skin.cirnoBlue.label, '琪露诺蓝');
    expect(Skin.cirnoBlue.seedColor, const Color(0xFF29B6F6));
    expect(Skin.values.map((skin) => skin.label).toList(), [
      '琪露诺蓝',
      '灵梦红',
      '早苗绿',
      '莎莎黄',
      '姆Q紫',
    ]);
    expect(Skin.values.any((skin) => skin.label == '小伞蓝'), isFalse);
  });

  test('旧版默认青会自动迁移并写回琪露诺蓝', () async {
    SharedPreferences.setMockInitialValues({'skin': 'defaultTeal'});
    await SkinManager.instance.load();

    expect(SkinManager.instance.value, Skin.cirnoBlue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('skin'), 'cirnoBlue');
  });

  test('已删除的小伞蓝回落到默认皮肤，其他皮肤保持不变', () async {
    SharedPreferences.setMockInitialValues({'skin': 'kogasaBlue'});
    await SkinManager.instance.load();
    expect(SkinManager.instance.value, Skin.cirnoBlue);

    SharedPreferences.setMockInitialValues({'skin': 'reimuRed'});
    await SkinManager.instance.load();
    expect(SkinManager.instance.value, Skin.reimuRed);
  });

  test('选择皮肤后持久化新的枚举名', () async {
    await SkinManager.instance.setSkin(Skin.marisaYellow);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('skin'), 'marisaYellow');
    expect(SkinManager.instance.value, Skin.marisaYellow);
  });
}
