import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum CrmLeadStatus {
  newLead('new', 'New', Color(0xFF2563EB)),
  contacted('contacted', 'Contacted', Color(0xFF0284C7)),
  qualified('qualified', 'Qualified', Color(0xFF4F46E5)),
  unqualified('unqualified', 'Unqualified', Color(0xFF64748B)),
  proposal('proposal', 'Proposal', Color(0xFF7C3AED)),
  negotiation('negotiation', 'Negotiation', Color(0xFFD97706)),
  converted('converted', 'Converted', Color(0xFF059669));

  const CrmLeadStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static CrmLeadStatus fromKey(String? value) {
    return CrmLeadStatus.values.firstWhere(
      (s) => s.key == value,
      orElse: () => CrmLeadStatus.newLead,
    );
  }
}

enum CrmLeadRating {
  hot('hot', 'Hot', Color(0xFFDC2626)),
  warm('warm', 'Warm', Color(0xFFD97706)),
  cold('cold', 'Cold', Color(0xFF0284C7));

  const CrmLeadRating(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static CrmLeadRating fromKey(String? value) {
    return CrmLeadRating.values.firstWhere(
      (r) => r.key == value,
      orElse: () => CrmLeadRating.warm,
    );
  }
}

const List<String> kCrmLeadSources = [
  'Website',
  'Referral',
  'Cold Call',
  'Social Media',
  'Partner',
  'Google Ads',
  'Trade Show / Event',
  'Walk In',
  'Other',
];

class CrmStage {
  const CrmStage({
    required this.id,
    required this.name,
    required this.sequence,
    required this.colorHex,
    this.ownerId = '',
  });

  final String id;
  final String name;
  final int sequence;
  final String colorHex;
  final String ownerId;

  Color get color {
    final cleaned = colorHex.replaceAll('#', '');
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    return parsed != null ? Color(parsed) : const Color(0xFF3B82F6);
  }

  factory CrmStage.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? <String, dynamic>{};
    return CrmStage(
      id: doc.id,
      name: (data['name'] as String?) ?? 'Stage',
      sequence: (data['sequence'] as num?)?.toInt() ?? 1,
      colorHex: (data['color'] as String?) ?? '#3B82F6',
      ownerId: (data['ownerId'] as String?) ?? '',
    );
  }
}

class CrmLead {
  const CrmLead({
    required this.id,
    required this.name,
    required this.contactName,
    required this.company,
    required this.email,
    required this.phone,
    required this.stageId,
    required this.stageName,
    required this.leadStatus,
    required this.rating,
    required this.priority,
    required this.expectedRevenue,
    required this.probability,
    required this.leadSource,
    required this.assignedTo,
    required this.assignedToName,
    required this.createdBy,
    required this.createdByName,
    this.createdByRole = '',
    required this.description,
    required this.notes,
    required this.isLost,
    this.isAdvanced = false,
    this.budgetAmount = 0.0,
    this.advanceAmount = 0.0,
    this.isCompleted = false,
    this.balanceAmount = 0.0,
    this.lostReason,
    this.expectedClosing,
    this.activityDate,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String contactName;
  final String company;
  final String email;
  final String phone;
  final String stageId;
  final String stageName;
  final CrmLeadStatus leadStatus;
  final CrmLeadRating rating;
  final int priority; // 0..3 stars
  final double expectedRevenue;
  final int probability;
  final String leadSource;
  final String assignedTo;
  final String assignedToName;
  final String createdBy;
  final String createdByName;
  final String createdByRole;
  final String description;
  final String notes;
  final bool isLost;
  final bool isAdvanced;
  final double budgetAmount;
  final double advanceAmount;
  final bool isCompleted;
  final double balanceAmount;
  final String? lostReason;
  final DateTime? expectedClosing;
  final DateTime? activityDate;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isAssignedByOther =>
      assignedTo.isNotEmpty && createdBy.isNotEmpty && createdBy != assignedTo;

  String get createdByRoleLabel {
    switch (createdByRole.trim().toLowerCase()) {
      case 'admin':
        return 'Admin';
      case 'bdm':
        return 'BDM';
      case 'sales_person':
      case 'salesperson':
        return 'Sales Person';
      case 'project_manager':
        return 'Project Manager';
      case 'developer':
        return 'Developer';
      case 'media_manager':
        return 'Media Manager';
      case 'media_team':
        return 'Media Team';
      default:
        return createdByRole.trim();
    }
  }

  String get assignedByDisplay {
    final name = createdByName.isNotEmpty ? createdByName : 'Manager';
    final role = createdByRoleLabel;
    return role.isNotEmpty ? 'Assigned by $name ($role)' : 'Assigned by $name';
  }

  factory CrmLead.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? <String, dynamic>{};
    return CrmLead(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      contactName: (d['contactName'] as String?) ?? '',
      company: (d['company'] as String?) ?? '',
      email: (d['email'] as String?) ?? '',
      phone: (d['phone'] as String?) ?? '',
      stageId: (d['stageId'] as String?) ?? '',
      stageName: (d['stageName'] as String?) ?? 'New',
      leadStatus: CrmLeadStatus.fromKey(d['leadStatus'] as String?),
      rating: CrmLeadRating.fromKey(d['rating'] as String?),
      priority: (d['priority'] as num?)?.toInt() ?? 0,
      expectedRevenue: (d['expectedRevenue'] as num?)?.toDouble() ?? 0.0,
      probability: (d['probability'] as num?)?.toInt() ?? 50,
      leadSource: (d['leadSource'] as String?) ?? 'Website',
      assignedTo: (d['assignedTo'] as String?) ?? '',
      assignedToName: (d['assignedToName'] as String?) ?? '',
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      createdByRole: (d['createdByRole'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      notes: (d['notes'] as String?) ?? '',
      isLost: (d['isLost'] as bool?) ?? false,
      isAdvanced: (d['isAdvanced'] as bool?) ?? false,
      budgetAmount: (d['budgetAmount'] as num?)?.toDouble() ?? 0.0,
      advanceAmount: (d['advanceAmount'] as num?)?.toDouble() ?? 0.0,
      isCompleted: (d['isCompleted'] as bool?) ?? false,
      balanceAmount: (d['balanceAmount'] as num?)?.toDouble() ?? 0.0,
      lostReason: d['lostReason'] as String?,
      expectedClosing: (d['expectedClosing'] as Timestamp?)?.toDate(),
      activityDate: (d['activityDate'] as Timestamp?)?.toDate(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

class CrmChatterItem {
  const CrmChatterItem({
    required this.id,
    required this.leadId,
    required this.type,
    required this.content,
    required this.senderId,
    required this.senderName,
    this.oldStage,
    this.newStage,
    this.reason,
    this.createdAt,
  });

  final String id;
  final String leadId;
  final String type; // message | note | stage_change | status_change
  final String content;
  final String senderId;
  final String senderName;
  final String? oldStage;
  final String? newStage;
  final String? reason;
  final DateTime? createdAt;

  factory CrmChatterItem.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    return CrmChatterItem(
      id: doc.id,
      leadId: (d['leadId'] as String?) ?? '',
      type: (d['type'] as String?) ?? 'note',
      content: (d['content'] as String?) ?? '',
      senderId: (d['senderId'] as String?) ?? '',
      senderName: (d['senderName'] as String?) ?? '',
      oldStage: d['oldStage'] as String?,
      newStage: d['newStage'] as String?,
      reason: d['reason'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
