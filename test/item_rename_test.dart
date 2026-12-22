import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/core/error/app_exception.dart';
import 'package:my_inventory/modules/item/data/port/item_port_impl.dart';
import 'package:my_inventory/modules/item/domain/entities/item.dart';
import 'package:my_inventory/modules/item/domain/ports/item_repo.dart';

class _RenameRepo implements ItemRepo {
  Item? stored;
  Item? updated;

  _RenameRepo(this.stored);

  @override
  Future<Item?> findById(int id) async => stored?.id == id ? stored : null;

  @override
  Future<void> update(Item item) async {
    updated = item;
    stored = item;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('快捷重命名只改名称，并保留分类、位置、价格、标签等信息', () async {
    final repo = _RenameRepo(
      Item(
        id: 7,
        name: '充电线',
        aliases: '数据线,快充线',
        categoryId: 3,
        locationId: 5,
        quantity: 2,
        unit: '根',
        status: Item.statusLoaned,
        purchaseDate: DateTime(2026, 1, 2),
        price: 39.9,
        warrantyUntil: DateTime(2027, 1, 2),
        expiryDate: DateTime(2030, 1, 2),
        notes: '放在抽屉左边',
      ),
    );
    final port = ItemPortImpl(repo);

    await port.rename(id: 7, name: '  桌面快充线  ');

    final renamed = repo.updated!;
    expect(renamed.name, '桌面快充线');
    expect(renamed.aliases, '数据线,快充线');
    expect(renamed.categoryId, 3);
    expect(renamed.locationId, 5);
    expect(renamed.quantity, 2);
    expect(renamed.unit, '根');
    expect(renamed.status, Item.statusLoaned);
    expect(renamed.price, 39.9);
    expect(renamed.purchaseDate, DateTime(2026, 1, 2));
    expect(renamed.warrantyUntil, DateTime(2027, 1, 2));
    expect(renamed.expiryDate, DateTime(2030, 1, 2));
    expect(renamed.notes, '放在抽屉左边');
  });

  test('快捷重命名拒绝空名称和不存在的物品', () async {
    final port = ItemPortImpl(_RenameRepo(const Item(id: 1, name: '旧名')));
    await expectLater(
      port.rename(id: 1, name: '   '),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      port.rename(id: 99, name: '新名'),
      throwsA(isA<NotFoundException>()),
    );
  });
}
