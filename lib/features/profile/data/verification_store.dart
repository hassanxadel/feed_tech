// Where the photos of the papers are kept. On the free Spark plan: inside Firestore, one page per document as a
// Blob (base64 would be a third bigger), in verification/{uid}/files/{type}_{page}. After a Blaze upgrade,
// FeatureFlags.papersInStorage moves new uploads to Cloud Storage (storage.rules already guard verification/).
// Either way the review itself is verification/{uid}, and docs/ADMIN.md has the size math.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:feedtech/core/env/feature_flags.dart';
import 'package:feedtech/features/profile/data/paper_image.dart';
import 'package:feedtech/features/profile/domain/business.dart';

abstract class VerificationFileStore {
  static VerificationFileStore get current => FeatureFlags.papersInStorage ? CloudStorageStore() : FirestoreBlobStore();

  /// Sends every page and the request for review together, so staff never see half a set, and replaces what was
  /// sent before (a page no longer sent is removed). With Firestore's offline queue on a phone, a send that was
  /// cut off by the app closing finishes the next time the app opens.
  Future<void> submit(String uid, String taxNumber, String registerNumber, List<PaperPage> pages);

  /// The pages of a request, for staff: read only when the request is opened.
  Future<List<PaperPage>> pages(String uid);

  /// Every page and the request, when the business deletes its account.
  Future<void> remove(String uid);
}

/// Every page id there can be, so a re-send can remove the ones it no longer has without reading first.
Iterable<String> get _allIds => [for (final t in papers.keys) for (var p = 1; p <= maxPages; p++) '${t}_$p'];

Map<String, Object> _request(String taxNumber, String registerNumber, List<PaperPage> pages) => {
      'status': 'pending',
      'taxNumber': taxNumber.trim(),
      'registerNumber': registerNumber.trim(),
      'pages': {for (final t in papers.keys) t: pages.where((p) => p.type == t).length},
      'submittedAt': FieldValue.serverTimestamp(),
    };

List<PaperPage> _inOrder(Iterable<PaperPage> pages) => pages.toList()
  ..sort((a, b) => a.type == b.type
      ? a.page.compareTo(b.page)
      : papers.keys.toList().indexOf(a.type).compareTo(papers.keys.toList().indexOf(b.type)));

class FirestoreBlobStore implements VerificationFileStore {
  FirebaseFirestore get _db => FirebaseFirestore.instance;

  @override
  Future<void> submit(String uid, String taxNumber, String registerNumber, List<PaperPage> pages) {
    final files = _db.collection('verification/$uid/files');
    final b = _db.batch();
    for (final p in pages) {
      b.set(files.doc(p.id), {
        'type': p.type,
        'page': p.page,
        'bytes': Blob(p.bytes),
        'width': p.width,
        'height': p.height,
        'sizeBytes': p.bytes.length,
        'uploadedAt': FieldValue.serverTimestamp(),
      });
    }
    for (final id in _allIds) {
      if (!pages.any((p) => p.id == id)) b.delete(files.doc(id));
    }
    // set, not merge: a re-send after a refusal clears the old decision and its reason.
    b.set(_db.doc('verification/$uid'), _request(taxNumber, registerNumber, pages));
    return b.commit();
  }

  @override
  Future<List<PaperPage>> pages(String uid) async => _inOrder([
        for (final d in (await _db.collection('verification/$uid/files').get()).docs)
          PaperPage(d['type'] as String, d['page'] as int, (d['bytes'] as Blob).bytes,
              width: d['width'] as int, height: d['height'] as int),
      ]);

  @override
  Future<void> remove(String uid) {
    final b = _db.batch();
    for (final id in _allIds) {
      b.delete(_db.doc('verification/$uid/files/$id'));
    }
    return (b..delete(_db.doc('verification/$uid'))).commit();
  }
}

/// For later, on Blaze: the bytes in Cloud Storage, the same request in Firestore. The pages go up first and the
/// request last, so staff still never see half a set.
class CloudStorageStore implements VerificationFileStore {
  Reference _ref(String uid, String id) => FirebaseStorage.instance.ref('verification/$uid/$id.jpg');

  @override
  Future<void> submit(String uid, String taxNumber, String registerNumber, List<PaperPage> pages) async {
    for (final p in pages) {
      await _ref(uid, p.id).putData(p.bytes, SettableMetadata(contentType: 'image/jpeg', customMetadata: {
        'width': '${p.width}',
        'height': '${p.height}',
      }));
    }
    for (final id in _allIds) {
      if (!pages.any((p) => p.id == id)) await _ref(uid, id).delete().catchError((Object _) {}); // never sent
    }
    await FirebaseFirestore.instance.doc('verification/$uid').set(_request(taxNumber, registerNumber, pages));
  }

  @override
  Future<List<PaperPage>> pages(String uid) async {
    final out = <PaperPage>[];
    for (final id in _allIds) {
      final ref = _ref(uid, id);
      final bytes = await ref.getData(paperMaxBytes).catchError((Object _) => null);
      if (bytes == null) continue;
      final meta = (await ref.getMetadata()).customMetadata ?? const {};
      final [type, page] = id.split('_');
      out.add(PaperPage(type, int.parse(page), bytes,
          width: int.tryParse(meta['width'] ?? '') ?? 0, height: int.tryParse(meta['height'] ?? '') ?? 0));
    }
    return _inOrder(out);
  }

  @override
  Future<void> remove(String uid) async {
    for (final id in _allIds) {
      await _ref(uid, id).delete().catchError((Object _) {}); // never sent
    }
    await FirebaseFirestore.instance.doc('verification/$uid').delete();
  }
}
