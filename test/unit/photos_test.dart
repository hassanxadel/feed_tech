import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:feedtech/core/data/photo_store.dart';
import 'package:feedtech/core/widgets/photos.dart';

void main() {
  test('TC-UNIT-067 a photo takes the first place nothing uses', () {
    expect(freePlace('me', []), 0);
    expect(freePlace('me', ['me_0.abc', 'me_2.abc']), 1);
    expect(freePlace('me', ['{"photos":["me_0.a","me_1.b"]}']), 2); // a saved draft
    expect(freePlace('me', ['you_0.a', 'oldRandomId', 'me_logo.a']), 0);
    expect(freePlace('me', [for (var i = 0; i < photoPlaces; i++) 'me_$i.a']), isNull);
  });

  test('TC-UNIT-068 the largest photo still fits what firestore.rules accept', () {
    expect(base64Encode(Uint8List(maxPhotoBytes)).length, lessThanOrEqualTo(300000));
  });

  test('TC-UNIT-069 a photo too big is made smaller, one that is not a picture is refused', () {
    final r = Random(1), noise = img.Image(width: 900, height: 700);
    for (final p in noise) {
      p.setRgb(r.nextInt(256), r.nextInt(256), r.nextInt(256)); // more detail than any real photo
    }
    final big = img.encodePng(noise);
    expect(big.length, greaterThan(maxPhotoBytes));
    final small = shrinkPhoto((big, maxPhotoBytes))!;
    expect(small.length, lessThanOrEqualTo(maxPhotoBytes));
    final d = img.decodeJpg(small)!;
    expect(d.width / d.height, closeTo(900 / 700, 0.02));
    expect(shrinkPhoto((Uint8List.fromList(utf8.encode('not a picture')), 5)), isNull);
  });
}
