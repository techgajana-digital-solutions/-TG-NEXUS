import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.sectionKey,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.isUnread,
    required this.icon,
    required this.color,
  });

  final String id;
  final String sectionKey;
  final String title;
  final String subtitle;
  final DateTime timestamp;
  final bool isUnread;
  final IconData icon;
  final Color color;
}

class AppNotificationsSummary {
  const AppNotificationsSummary({
    required this.badgeCounts,
    required this.notifications,
    required this.totalUnread,
  });

  static const empty = AppNotificationsSummary(
    badgeCounts: {},
    notifications: [],
    totalUnread: 0,
  );

  final Map<String, int> badgeCounts;
  final List<AppNotificationItem> notifications;
  final int totalUnread;
}

class NotificationService {
  NotificationService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final Map<String, Map<String, DateTime>> _optimisticSeen = {};

  DocumentReference<Map<String, dynamic>> _docRef(String uid) =>
      _firestore.collection('user_read_states').doc(uid);

  Stream<Map<String, DateTime>> watchSectionReadTimes(String uid) {
    return _docRef(uid).snapshots().map((snap) {
      final out = <String, DateTime>{
        ...?_optimisticSeen[uid],
      };
      final data = snap.data();
      if (data != null) {
        for (final entry in data.entries) {
          final v = entry.value;
          if (v is Timestamp) {
            final dt = v.toDate();
            final prev = out[entry.key];
            if (prev == null || dt.isAfter(prev)) {
              out[entry.key] = dt;
            }
          }
        }
      }
      return out;
    });
  }

  Future<void> markSectionSeen(String uid, String sectionKey) async {
    final now = DateTime.now().add(const Duration(seconds: 2));
    (_optimisticSeen[uid] ??= {})[sectionKey] = now;
    await _docRef(uid).set(
      {sectionKey: Timestamp.fromDate(now)},
      SetOptions(merge: true),
    );
  }

  Future<void> markAllSeen(String uid, Iterable<String> sectionKeys) async {
    if (sectionKeys.isEmpty) return;
    final now = DateTime.now().add(const Duration(seconds: 2));
    final map = (_optimisticSeen[uid] ??= {});
    final payload = <String, dynamic>{};
    for (final k in sectionKeys) {
      map[k] = now;
      payload[k] = Timestamp.fromDate(now);
    }
    await _docRef(uid).set(payload, SetOptions(merge: true));
  }
}
