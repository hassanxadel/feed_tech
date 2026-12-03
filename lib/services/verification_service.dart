// Business verification. The commercial register and the tax card (a photo or a PDF) are uploaded to Cloud
// Storage under verification/{uid}/, which only the business and FeedTech staff can open (storage.rules).
// Staff decide in the admin dashboard (lib/admin); only they can set `verified` (firestore.rules).
//
// moderation/{uid}, seen only by the business and staff: papers = 'sent' (waiting) | 'approved' | 'rejected',
// papersAt, papersReason (why it was rejected, or why the badge was removed), suspendReason.
// users/{uid} (public) carries only the outcome: verified (the "موثّق" badge) and suspended.

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:feedtech/services/firebase_service.dart';

/// The papers, in the order they are asked for.
const papers = {'register': 'السجل التجاري', 'taxCard': 'البطاقة الضريبية'};

/// Largest file accepted (storage.rules allows up to 10 MB; smaller uploads finish on a weak connection).
const maxPaperBytes = 5 * 1024 * 1024;

/// A chosen paper: a photo (JPEG) or a PDF.
class PaperFile {
  const PaperFile(this.bytes, this.type, [this.name = '']);
  final Uint8List bytes;
  final String type; // MIME type: image/jpeg or application/pdf
  final String name;
  bool get isPdf => type == 'application/pdf';
}

Reference paperRef(String uid, String key) => FirebaseStorage.instance.ref('verification/$uid/$key');

/// Uploads both papers. [onProgress] gets 0..1 for the whole upload.
Future<void> uploadPapers(Map<String, PaperFile> files, {void Function(double)? onProgress}) async {
  final total = files.values.fold<int>(0, (n, f) => n + f.bytes.length);
  var done = 0;
  for (final e in files.entries) {
    final task = paperRef(myUid, e.key).putData(e.value.bytes, SettableMetadata(contentType: e.value.type));
    final sub = task.snapshotEvents.listen((s) => onProgress?.call((done + s.bytesTransferred) / total));
    try {
      await task;
    } finally {
      await sub.cancel();
    }
    done += e.value.bytes.length;
  }
}

/// The business's review record (firestore.rules: only the business and staff can read it).
DocumentReference<Json> moderationOf(String uid) => db.doc('moderation/$uid');

/// Puts the business in the review queue (after [uploadPapers]); written with `SetOptions(merge: true)`,
/// so a new sending clears an old refusal reason.
Json papersSent() => {'papers': 'sent', 'papersAt': FieldValue.serverTimestamp(), 'papersReason': FieldValue.delete()};

/// Account deletion: removes the papers. A missing file (or no Storage yet) is not an error.
Future<void> deletePapers(String uid) => Future.wait([
      for (final k in papers.keys) paperRef(uid, k).delete().then((_) {}, onError: (Object _) {}),
    ]);

/// What the business sees on its profile.
enum PapersStatus { none, review, verified, rejected }

PapersStatus papersStatus(Json user, Json? review) => user['verified'] == true
    ? PapersStatus.verified
    : switch (review?['papers']) {
        'sent' => PapersStatus.review,
        'rejected' => PapersStatus.rejected,
        _ => PapersStatus.none
      };

/// Verified businesses, loaded once per session with the catalogue.
/// shortcut: a business verified while someone has the app open gets its badge on their screens after
/// their next start; read `users/{uid}.verified` live if that ever matters.
class Verified {
  static var _ids = <String>{};
  static bool has(String? uid) => _ids.contains(uid);

  /// Badges are extra: if the read fails, the app still opens, just without them.
  static Future<void> load() async {
    _ids = await db
        .collection('users')
        .where('verified', isEqualTo: true)
        .get()
        .then((s) => {for (final d in s.docs) d.id}, onError: (_) => <String>{}); // no badges this session
  }
}
