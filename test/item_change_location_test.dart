// 回归测试：物品移动到"未分类"= 清空 location_id + 记录 toLocationId 为 null 的 move 事件。
import 'package:flutter_test/flutter_test.dart';

import 'package:my_inventory/core/di/port_registry.dart';
import 'package:my_inventory/modules/event/domain/entities/event.dart';
import 'package:my_inventory/modules/event/domain/ports/event_port.dart';
import 'package:my_inventory/modules/item/data/port/item_port_impl.dart';
import 'package:my_inventory/modules/item/domain/entities/item.dart';
import 'package:my_inventory/modules/item/domain/ports/item_repo.dart';

class _FakeItemRepo implements ItemRepo {
  Item stored = const Item(id: 1, name: '测试物品', locationId: 5);
  Item? updated;

  @override
  Future<Item?> findById(int id) async => stored;

  @override
  Future<void> update(Item item) async {
    updated = item;
    stored = item;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _FakeEventPort implements EventPort {
  final List<Event> events = <Event>[];

  @override
  Future<int> append(Event event) async {
    events.add(event);
    return events.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

void main() {
  test('移到未分类：清空位置并写入 move 事件', () async {
    PortRegistry.instance.reset();
    final events = _FakeEventPort();
    PortRegistry.instance.register<EventPort>(events);
    final repo = _FakeItemRepo();
    final port = ItemPortImpl(repo);

    await port.changeLocation(itemId: 1, toLocationId: null);

    expect(repo.updated, isNotNull);
    expect(repo.updated!.locationId, isNull);
    expect(repo.updated!.name, '测试物品');

    expect(events.events, hasLength(1));
    final move = events.events.single;
    expect(move.type, Event.typeMove);
    expect(move.itemId, 1);
    expect(move.fromLocationId, 5);
    expect(move.toLocationId, isNull);
  });
}
