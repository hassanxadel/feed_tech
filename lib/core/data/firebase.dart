// Firestore handle and helpers for the data layer only. Screens never import this file: they go
// through the repositories in lib/app/di.dart.

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

typedef Json = Map<String, dynamic>;
typedef Doc = DocumentSnapshot<Json>;
typedef QDoc = QueryDocumentSnapshot<Json>;

final db = FirebaseFirestore.instance;

/// The signed-in user's id (repositories are only used while signed in).
String get authUid => FirebaseAuth.instance.currentUser!.uid;

/// Firestore time → DateTime. A write still waiting for the server counts as "now".
DateTime timeOf(Object? t) => t is Timestamp ? t.toDate() : (t is DateTime ? t : DateTime.now());

DateTime? timeOrNull(Object? t) => t == null ? null : timeOf(t);

int intOf(Object? v, [int fallback = 0]) => (v as num?)?.toInt() ?? fallback;

String strOf(Object? v) => v is String ? v : '';

List<String> strings(Object? v) => v is List ? [for (final x in v) if (x is String) x] : const [];

/// The query's documents mapped to entities, kept live.
Stream<List<T>> liveList<T>(Query<Json> q, T Function(QDoc) map) =>
    q.snapshots().map((s) => [for (final d in s.docs) map(d)]);

/// One document mapped to an entity (null when it does not exist), kept live.
Stream<T?> liveOne<T>(DocumentReference<Json> ref, T Function(Doc) map) =>
    ref.snapshots().map((d) => d.exists ? map(d) : null);

/// [FeatureFlags.appNotifies], live. A project without the document (or whose rules do not know it) counts as off.
Stream<bool> watchAppNotifies() => db
    .doc('config/app')
    .snapshots()
    .map((d) => d.exists && d.data()?['notifications'] != 'functions')
    .transform(StreamTransformer.fromHandlers(handleError: (_, __, sink) => sink.add(false)));
