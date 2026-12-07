import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/features/deals/domain/deal_rules.dart';

void main() {
  DealStatus? after(DealAction a, {required bool mine, DealStatus from = DealStatus.negotiating}) =>
      nextStatus(from, a, actorMadeLastOffer: mine);

  test('TC-UNIT-046 nobody accepts, declines or answers their own price', () {
    for (final a in [DealAction.accept, DealAction.decline, DealAction.counter]) {
      expect(after(a, mine: true), isNull, reason: a.name);
    }
  });

  test('TC-UNIT-047 the other side can accept, decline or send another price', () {
    expect(after(DealAction.accept, mine: false), DealStatus.agreed);
    expect(after(DealAction.decline, mine: false), DealStatus.declined);
    expect(after(DealAction.counter, mine: false), DealStatus.negotiating); // the talk stays open
  });

  test('TC-UNIT-048 either side may walk away while the talk is open', () {
    expect(after(DealAction.cancel, mine: true), DealStatus.cancelled);
    expect(after(DealAction.cancel, mine: false), DealStatus.cancelled);
  });

  test('TC-UNIT-049 agreed, declined and cancelled are final', () {
    for (final from in [DealStatus.agreed, DealStatus.declined, DealStatus.cancelled]) {
      for (final a in DealAction.values) {
        for (final mine in [true, false]) {
          expect(after(a, mine: mine, from: from), isNull, reason: '${from.name} ${a.name}');
        }
      }
    }
  });

  test('TC-UNIT-050 order steps: only the seller confirms, both can mark delivery or cancel, then it is closed', () {
    expect(orderMoves('new', isSeller: true), ['confirmed', 'cancelled']);
    expect(orderMoves('new', isSeller: false), ['cancelled']);
    for (final isSeller in [true, false]) {
      expect(orderMoves('confirmed', isSeller: isSeller), ['delivered', 'cancelled']);
      expect(orderMoves('delivered', isSeller: isSeller), isEmpty);
      expect(orderMoves('cancelled', isSeller: isSeller), isEmpty);
    }
  });
}
