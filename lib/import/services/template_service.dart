import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/template_models.dart';

/// Quota-safe Firestore & cached revision-check service for Share-Code templates.
/// - Publish: 1 Firestore write (`shared_templates/{code}`)
/// - Import: 1 Firestore read (`shared_templates/{code}`)
/// - Update check: max 1 read per 12 hours per template (cached in SharedPreferences)
class TemplateService {
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;

  TemplateService({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _firestore = firestore ?? (Firebase.apps.isNotEmpty ? FirebaseFirestore.instance : null),
        _auth = auth ?? (Firebase.apps.isNotEmpty ? FirebaseAuth.instance : null);

  static const String _chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const Duration _updateCheckInterval = Duration(hours: 12);

  static String generateShareCode() {
    final rng = Random.secure();
    final part1 = List.generate(4, (_) => _chars[rng.nextInt(_chars.length)]).join();
    final part2 = List.generate(3, (_) => _chars[rng.nextInt(_chars.length)]).join();
    return '$part1-$part2';
  }

  /// Publishes a PII-free template in **1 Firestore write** and returns the share code.
  Future<String> publishTemplate(SharedTemplate template) async {
    final db = _firestore;
    final uid = _auth?.currentUser?.uid;
    if (db == null || uid == null || uid.isEmpty) {
      throw StateError('Sign in required to publish a share-code template.');
    }

    final code = template.code.isNotEmpty ? template.code.toUpperCase() : generateShareCode();
    final jsonSize = template.toJsonString().length;
    if (jsonSize > 200000) {
      throw ArgumentError('Template exceeds 200 KB size cap.');
    }

    await db.collection('shared_templates').doc(code).set({
      ...template.toJsonMap(),
      'code': code,
      'ownerUid': uid,
      'reportCount': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return code;
  }

  /// Imports a template by share code in **1 Firestore read**.
  Future<SharedTemplate?> fetchByCode(String rawCode) async {
    final db = _firestore;
    final code = rawCode.trim().toUpperCase();
    if (db == null || code.isEmpty) return null;

    final doc = await db.collection('shared_templates').doc(code).get();
    final data = doc.data();
    if (!doc.exists || data == null) return null;

    final template = SharedTemplate.fromJsonMap(data, docId: doc.id);
    await _cacheLinkedTemplate(code, template.rev);
    return template;
  }

  /// Checks whether a linked template has a newer `rev` at most once per 12 hours.
  Future<int?> checkForUpdateIfStale(String code, int localRev) async {
    final db = _firestore;
    final normCode = code.trim().toUpperCase();
    if (db == null || normCode.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    final lastCheckedMs = prefs.getInt('tpl_checked_$normCode') ?? 0;
    final cachedRemoteRev = prefs.getInt('tpl_remote_rev_$normCode');
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (nowMs - lastCheckedMs < _updateCheckInterval.inMilliseconds && cachedRemoteRev != null) {
      return cachedRemoteRev > localRev ? cachedRemoteRev : null;
    }

    final doc = await db.collection('shared_templates').doc(normCode).get();
    final remoteRev = (doc.data()?['rev'] as num?)?.toInt();
    if (remoteRev == null) return null;

    await prefs.setInt('tpl_checked_$normCode', nowMs);
    await prefs.setInt('tpl_remote_rev_$normCode', remoteRev);

    return remoteRev > localRev ? remoteRev : null;
  }

  /// Increments report counter on a template (or submits a report entry).
  Future<void> reportTemplate(String code, String reason) async {
    final db = _firestore;
    final uid = _auth?.currentUser?.uid;
    if (db == null || uid == null || uid.isEmpty) return;

    await db.collection('shared_templates').doc(code.trim().toUpperCase()).collection('reports').doc(uid).set({
      'reason': reason.trim(),
      'reportedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _cacheLinkedTemplate(String code, int rev) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('tpl_checked_$code', DateTime.now().millisecondsSinceEpoch);
      await prefs.setInt('tpl_remote_rev_$code', rev);
    } catch (_) {}
  }
}
