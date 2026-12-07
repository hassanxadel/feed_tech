// Product and logo photos.

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:feedtech/core/data/drafts.dart';
import 'package:feedtech/core/data/firebase.dart';
import 'package:feedtech/core/utils/validators.dart';

// shortcut: photos are stored compressed in Firestore because the project is on the free Spark plan, where
// Firebase Storage needs Blaze. Move them to Storage after upgrading.
//
// So that they cannot fill the free 1 GB, an account has a fixed number of places: {uid}_0 … {uid}_39 and
// {uid}_logo (firestore.rules). Ads and profiles keep "document.version": a place used again gets a new version,
// so no phone shows the old photo from its cache. Ids from before this have no version and still open.

const photoPlaces = 40;

/// firestore.rules accept 300,000 characters of base64, which is 225,000 bytes.
const maxPhotoBytes = 220 * 1000;

final _photoCache = <String, Uint8List>{};

DocumentReference<Json> _photo(String photo) => db.collection('photos').doc(photo.split('.').first);

Future<String> savePhoto(Uint8List bytes, {bool logo = false}) async {
  final id = '${authUid}_${logo ? 'logo' : await _freePlace()}';
  final data = {'owner': authUid, 'data': base64Encode(bytes), 'at': FieldValue.serverTimestamp()};
  try {
    await _photo(id).set(data);
  } on FirebaseException catch (e) {
    if (e.code != 'permission-denied') rethrow;
    // The test project's older rules cannot replace a photo, only delete and create it.
    await _photo(id).delete();
    await _photo(id).set(data);
  }
  final photo = '$id.${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
  _photoCache[photo] = bytes;
  return photo;
}

Future<int> _freePlace() async {
  final ads = await db.collection('ads').where('sellerId', isEqualTo: authUid).get();
  final profile = await db.doc('users/$authUid').get();
  final place = freePlace(authUid, [
    for (final a in ads.docs) ...strings(a.data()['photos']),
    ...strings(profile.data()?['gallery']),
    await Drafts.all(), // photos of an ad not published yet
  ]);
  if (place == null) {
    throw const ValidationError('وصلت إلى $photoPlaces صورة، وهو الحد الأقصى. احذف إعلاناً قديماً أو صورة من صفحتك ثم حاول مرة أخرى.');
  }
  return place;
}

/// The first of [uid]'s places that [texts] do not mention; null when all are in use.
int? freePlace(String uid, Iterable<String> texts) {
  final place = RegExp('${RegExp.escape(uid)}_([0-9]+)[.]');
  final used = {for (final t in texts) for (final m in place.allMatches(t)) int.parse(m[1]!)};
  for (var i = 0; i < photoPlaces; i++) {
    if (!used.contains(i)) return i;
  }
  return null;
}

/// After nothing shows them any more. Best effort: one left behind is replaced when its place is used again.
void deletePhotos(Iterable<String> photos) {
  for (final p in photos) {
    _photoCache.remove(p);
    _photo(p).delete().ignore();
  }
}

Future<Uint8List?> loadPhoto(String photo) async {
  if (_photoCache.containsKey(photo)) return _photoCache[photo];
  final data = (await _photo(photo).get()).data()?['data'];
  if (data is! String) return null;
  return _photoCache[photo] = base64Decode(data);
}
