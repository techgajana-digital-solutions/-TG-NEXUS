import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum MeetingStatus {
  scheduled('scheduled', 'Scheduled', Color(0xFF2563EB)),
  completed('completed', 'Completed', Color(0xFF059669)),
  cancelled('cancelled', 'Cancelled', Color(0xFFDC2626));

  const MeetingStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static MeetingStatus fromKey(String? value) {
    return MeetingStatus.values.firstWhere(
      (s) => s.key == value,
      orElse: () => MeetingStatus.scheduled,
    );
  }
}

class MeetingRecord {
  const MeetingRecord({
    required this.id,
    required this.title,
    required this.description,
    required this.dateTime,
    required this.durationMinutes,
    required this.location,
    required this.participants,
    required this.status,
    required this.ownerId,
    required this.ownerName,
    this.ownerRole = '',
    this.relatedLeadName,
    this.projectId,
    this.projectName,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String description;
  final DateTime dateTime;
  final int durationMinutes;
  final String location;
  final String participants;
  final MeetingStatus status;
  final String ownerId;
  final String ownerName;
  final String ownerRole;
  final String? relatedLeadName;
  final String? projectId;
  final String? projectName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory MeetingRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    return MeetingRecord(
      id: doc.id,
      title: (d['title'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      dateTime: (d['dateTime'] as Timestamp?)?.toDate() ?? DateTime.now(),
      durationMinutes: (d['durationMinutes'] as num?)?.toInt() ?? 30,
      location: (d['location'] as String?) ?? '',
      participants: (d['participants'] as String?) ?? '',
      status: MeetingStatus.fromKey(d['status'] as String?),
      ownerId: (d['ownerId'] as String?) ?? '',
      ownerName: (d['ownerName'] as String?) ?? '',
      ownerRole: (d['ownerRole'] as String?) ?? '',
      relatedLeadName: d['relatedLeadName'] as String?,
      projectId: d['projectId'] as String?,
      projectName: d['projectName'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}
