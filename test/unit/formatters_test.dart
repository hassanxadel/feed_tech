import 'package:flutter_test/flutter_test.dart';

import 'package:feedtech/core/constants/egypt_places.dart';
import 'package:feedtech/core/utils/formatters.dart';

void main() {
  test('TC-UNIT-020 Arabic counting agrees with the number', () {
    expect([for (final n in [1, 2, 7, 10, 11, 57, 100, 103, 111]) count(n, adsN)],
        ['إعلان واحد', 'إعلانان', '7 إعلانات', '10 إعلانات', '11 إعلاناً', '57 إعلاناً', '100 إعلان', '103 إعلانات', '111 إعلاناً']);
  });

  test('TC-UNIT-021 places: governorate of a city, and labels for old and new profiles', () {
    expect(govOf('العبور'), 'القليوبية');
    expect(govOf('الجيزة'), 'الجيزة');
    expect(govOf('مكان غير معروف'), '');
    expect(placeLabel('العاشر من رمضان'), 'العاشر من رمضان، الشرقية');
    expect(placeLabel('بنها', 'القليوبية'), 'بنها، القليوبية');
    expect(egyptPlaces.length, 27);
  });
}
