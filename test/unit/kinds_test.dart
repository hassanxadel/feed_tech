import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/constants/app_constants.dart';

void main() {
  test('TC-UNIT-022 business types set buy / sell / both, and older profiles map back to a type', () {
    expect({for (final k in kinds.entries) k.key: k.value.role}, {'factory': 'buy', 'trader': 'both', 'supplier': 'sell'});
    for (final k in kinds.keys) {
      expect(kindOf({'role': kinds[k]!.role}), k); // profiles made before `kind` existed
    }
    expect(kindOf({'kind': 'trader', 'role': 'buy'}), 'trader'); // a saved type wins
  });
}
