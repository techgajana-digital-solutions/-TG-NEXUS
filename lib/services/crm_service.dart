import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/crm_models.dart';

class CrmServiceException implements Exception {
  const CrmServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class CrmService {
  CrmService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _stagesRef =>
      _firestore.collection('crm_stages');
  CollectionReference<Map<String, dynamic>> get _leadsRef =>
      _firestore.collection('crm_leads');
  CollectionReference<Map<String, dynamic>> get _chatterRef =>
      _firestore.collection('crm_chatter');

  static const _defaultSalesPersonStages = [
    {'name': 'New', 'sequence': 1, 'color': '#3B82F6'},
    {'name': 'Qualified', 'sequence': 2, 'color': '#F59E0B'},
    {'name': 'Proposition', 'sequence': 3, 'color': '#8B5CF6'},
    {'name': 'Won', 'sequence': 4, 'color': '#10B981'},
    {'name': 'Lost', 'sequence': 5, 'color': '#EF4444'},
  ];

  static bool isBdmOnlyStageName(String name) {
    final lower = name.trim().toLowerCase();
    return lower == 'advanced' || lower == 'advance' || lower == 'completed';
  }

  Future<void> ensureStagesForUser(AppUser user) async {
    if (user.role == UserRole.salesPerson) {
      final snap =
          await _stagesRef.where('ownerId', isEqualTo: user.uid).get();
      if (snap.docs.isEmpty) {
        final batch = _firestore.batch();
        for (final s in _defaultSalesPersonStages) {
          final ref = _stagesRef.doc();
          batch.set(ref, {
            'name': s['name'],
            'sequence': s['sequence'],
            'color': s['color'],
            'ownerId': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
        await batch.commit();
      } else {
        final hasLost = snap.docs.any(
          (d) =>
              ((d.data()['name'] as String?) ?? '').trim().toLowerCase() ==
              'lost',
        );
        if (!hasLost) {
          var maxSeq = 0;
          for (final d in snap.docs) {
            final seq = (d.data()['sequence'] as num?)?.toInt() ?? 0;
            if (seq > maxSeq) maxSeq = seq;
          }
          await _stagesRef.add({
            'name': 'Lost',
            'sequence': maxSeq + 1,
            'color': '#EF4444',
            'ownerId': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }
      return;
    }

    // BDM / Admin: ensure global BDM-only stages ('Advanced', 'Completed') exist once.
    final snap = await _stagesRef.get();
    final globalDocs = snap.docs
        .where((d) => ((d.data()['ownerId'] as String?) ?? '').isEmpty)
        .toList();

    final advDocs = globalDocs.where((d) {
      final name = ((d.data()['name'] as String?) ?? '').trim().toLowerCase();
      return name == 'advanced' || name == 'advance';
    }).toList();
    if (advDocs.length > 1) {
      final keepId = advDocs.first.id;
      final batch = _firestore.batch();
      for (var i = 1; i < advDocs.length; i++) {
        final dupId = advDocs[i].id;
        final leadsInDup =
            await _leadsRef.where('stageId', isEqualTo: dupId).get();
        for (final l in leadsInDup.docs) {
          batch.update(l.reference, {
            'stageId': keepId,
            'stageName': 'Advanced',
          });
        }
        batch.delete(advDocs[i].reference);
      }
      await batch.commit();
    }

    var maxSeq = 4;
    var hasWonAnywhere = snap.docs.any(
      (d) =>
          ((d.data()['name'] as String?) ?? '').trim().toLowerCase() == 'won',
    );
    var hasAdvanced = false;
    var hasCompleted = false;
    for (final d in globalDocs) {
      final seq = (d.data()['sequence'] as num?)?.toInt() ?? 0;
      if (seq > maxSeq) maxSeq = seq;
      final lower = ((d.data()['name'] as String?) ?? '').trim().toLowerCase();
      if (lower == 'advanced' || lower == 'advance') hasAdvanced = true;
      if (lower == 'completed') hasCompleted = true;
    }

    if (!hasWonAnywhere) {
      await _stagesRef.add({
        'name': 'Won',
        'sequence': 4,
        'color': '#10B981',
        'ownerId': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    if (!hasAdvanced) {
      maxSeq++;
      await _stagesRef.add({
        'name': 'Advanced',
        'sequence': maxSeq,
        'color': '#0D9488',
        'ownerId': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    if (!hasCompleted) {
      maxSeq++;
      await _stagesRef.add({
        'name': 'Completed',
        'sequence': maxSeq,
        'color': '#059669',
        'ownerId': '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Stream<List<CrmStage>> watchStages(AppUser user) {
    ensureStagesForUser(user);
    if (user.role == UserRole.salesPerson) {
      return _stagesRef
          .where('ownerId', isEqualTo: user.uid)
          .snapshots()
          .map((s) {
        final list = s.docs
            .map(CrmStage.fromFirestore)
            .where((st) => !isBdmOnlyStageName(st.name))
            .toList()
          ..sort((a, b) => a.sequence.compareTo(b.sequence));
        return list;
      });
    }
    return _stagesRef.orderBy('sequence').snapshots().map(
          (s) => s.docs.map(CrmStage.fromFirestore).toList(),
        );
  }

  Future<void> createStage({
    required String name,
    required String colorHex,
    required AppUser actor,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const CrmServiceException('Stage name is required.');
    }
    if (actor.role == UserRole.salesPerson && isBdmOnlyStageName(trimmed)) {
      throw const CrmServiceException(
        'Advanced and Completed are BDM-only stages.',
      );
    }
    final ownerId = actor.role == UserRole.salesPerson ? actor.uid : '';
    final existing =
        await _stagesRef.where('ownerId', isEqualTo: ownerId).get();
    var maxSeq = 0;
    for (final doc in existing.docs) {
      final existingName =
          ((doc.data()['name'] as String?) ?? '').trim().toLowerCase();
      if (existingName == trimmed.toLowerCase()) {
        throw const CrmServiceException(
          'A stage with this name already exists.',
        );
      }
      final seq = (doc.data()['sequence'] as num?)?.toInt() ?? 0;
      if (seq > maxSeq) maxSeq = seq;
    }

    await _stagesRef.add({
      'name': trimmed,
      'sequence': maxSeq + 1,
      'color': colorHex,
      'ownerId': ownerId,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> updateStage({
    required CrmStage stage,
    required String name,
    required String colorHex,
    required AppUser actor,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const CrmServiceException('Stage name is required.');
    }

    final batch = _firestore.batch();
    batch.update(_stagesRef.doc(stage.id), {
      'name': trimmed,
      'color': colorHex,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (trimmed != stage.name) {
      final Query<Map<String, dynamic>> q =
          (actor.role == UserRole.admin || actor.role == UserRole.bdm)
              ? _leadsRef.where('stageId', isEqualTo: stage.id)
              : _leadsRef
                  .where('stageId', isEqualTo: stage.id)
                  .where(
                    Filter.or(
                      Filter('assignedTo', isEqualTo: actor.uid),
                      Filter('createdBy', isEqualTo: actor.uid),
                    ),
                  );
      final leadsSnap = await q.get();
      for (final doc in leadsSnap.docs) {
        batch.update(doc.reference, {'stageName': trimmed});
      }
    }

    await batch.commit();
  }

  Future<void> deleteStage(String stageId, {required AppUser actor}) async {
    final allStages = actor.role == UserRole.salesPerson
        ? await _stagesRef.where('ownerId', isEqualTo: actor.uid).get()
        : await _stagesRef.get();
    if (allStages.docs.length <= 1) {
      throw const CrmServiceException(
        'Cannot delete the last remaining pipeline stage.',
      );
    }
    final Query<Map<String, dynamic>> q =
        (actor.role == UserRole.admin || actor.role == UserRole.bdm)
            ? _leadsRef.where('stageId', isEqualTo: stageId).limit(1)
            : _leadsRef
                .where('stageId', isEqualTo: stageId)
                .where(
                  Filter.or(
                    Filter('assignedTo', isEqualTo: actor.uid),
                    Filter('createdBy', isEqualTo: actor.uid),
                  ),
                )
                .limit(1);
    final leadsInStage = await q.get();
    if (leadsInStage.docs.isNotEmpty) {
      throw const CrmServiceException(
        'Move or delete all leads in this stage before deleting the stage.',
      );
    }
    await _stagesRef.doc(stageId).delete();
  }

  Future<void> reorderStages(List<CrmStage> orderedStages) async {
    final batch = _firestore.batch();
    for (var i = 0; i < orderedStages.length; i++) {
      batch.update(_stagesRef.doc(orderedStages[i].id), {
        'sequence': i + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Stream<List<CrmLead>> watchLeadsForUser(AppUser user) {
    final Query<Map<String, dynamic>> query;
    if (user.role == UserRole.admin || user.role == UserRole.bdm) {
      query = _leadsRef;
    } else {
      query = _leadsRef.where(
        Filter.or(
          Filter('assignedTo', isEqualTo: user.uid),
          Filter('createdBy', isEqualTo: user.uid),
        ),
      );
    }

    return query.snapshots().map((snap) {
      var list = snap.docs.map(CrmLead.fromFirestore).toList();
      if (user.role == UserRole.salesPerson) {
        list = list
            .where(
              (l) => !l.isLost && l.stageName.trim().toLowerCase() != 'lost',
            )
            .toList();
      }
      list.sort((a, b) {
        final aTime = a.createdAt ?? DateTime(2000);
        final bTime = b.createdAt ?? DateTime(2000);
        return bTime.compareTo(aTime);
      });
      return list;
    });
  }

  Stream<List<CrmChatterItem>> watchChatter(String leadId) {
    return _chatterRef
        .where('leadId', isEqualTo: leadId)
        .orderBy('createdAt')
        .snapshots()
        .map((s) => s.docs.map(CrmChatterItem.fromFirestore).toList());
  }

  Future<String> createLead({
    required String name,
    required String contactName,
    required String company,
    required String email,
    required String phone,
    required CrmStage stage,
    required CrmLeadStatus leadStatus,
    required CrmLeadRating rating,
    required int priority,
    required double expectedRevenue,
    required int probability,
    required String leadSource,
    required String assignedTo,
    required String assignedToName,
    required AppUser creator,
    required String description,
    required String notes,
    DateTime? expectedClosing,
    DateTime? activityDate,
  }) async {
    final trimmedName = name.trim();
    final trimmedPhone = phone.trim();
    final normalizedEmail = email.trim().toLowerCase();

    if (trimmedName.isEmpty) {
      throw const CrmServiceException('Lead / Opportunity name is required.');
    }
    if (trimmedPhone.length != 10) {
      throw const CrmServiceException('Phone number must be exactly 10 digits.');
    }

    // Prevent duplicate leads by phone or email within visible scope
    if (creator.role == UserRole.bdm || creator.role == UserRole.admin) {
      final dupPhone = await _leadsRef
          .where('phone', isEqualTo: trimmedPhone)
          .limit(1)
          .get();
      if (dupPhone.docs.isNotEmpty) {
        throw const CrmServiceException(
          'A lead with this phone number already exists.',
        );
      }
      if (normalizedEmail.isNotEmpty) {
        final dupEmail = await _leadsRef
            .where('email', isEqualTo: normalizedEmail)
            .limit(1)
            .get();
        if (dupEmail.docs.isNotEmpty) {
          throw const CrmServiceException(
            'A lead with this email address already exists.',
          );
        }
      }
    }

    final docRef = _leadsRef.doc();
    final batch = _firestore.batch();

    batch.set(docRef, {
      'name': trimmedName,
      'contactName': contactName.trim(),
      'company': company.trim(),
      'email': normalizedEmail,
      'phone': trimmedPhone,
      'stageId': stage.id,
      'stageName': stage.name,
      'leadStatus': leadStatus.key,
      'rating': rating.key,
      'priority': priority,
      'expectedRevenue': expectedRevenue,
      'probability': probability,
      'leadSource': leadSource,
      'assignedTo': assignedTo.isEmpty ? creator.uid : assignedTo,
      'assignedToName':
          assignedToName.isEmpty ? creator.name : assignedToName,
      'createdBy': creator.uid,
      'createdByName': creator.name,
      'createdByRole': creator.role.key,
      'description': description.trim(),
      'notes': notes.trim(),
      'isLost': false,
      'expectedClosing':
          expectedClosing != null ? Timestamp.fromDate(expectedClosing) : null,
      'activityDate':
          activityDate != null ? Timestamp.fromDate(activityDate) : null,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final chatterDoc = _chatterRef.doc();
    batch.set(chatterDoc, {
      'leadId': docRef.id,
      'type': creator.role == UserRole.bdm ? 'lead_created' : 'note',
      'content': creator.role == UserRole.bdm
          ? 'Lead created in stage ${stage.name} and assigned to ${assignedToName.isEmpty ? creator.name : assignedToName}'
          : 'Lead created in stage ${stage.name}',
      'senderId': creator.uid,
      'senderName': creator.name,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
    return docRef.id;
  }

  Future<void> updateLead({
    required CrmLead existing,
    required String name,
    required String contactName,
    required String company,
    required String email,
    required String phone,
    required CrmLeadStatus leadStatus,
    required CrmLeadRating rating,
    required int priority,
    required double expectedRevenue,
    required int probability,
    required String leadSource,
    required String assignedTo,
    required String assignedToName,
    required String description,
    required String notes,
    required AppUser actor,
    DateTime? expectedClosing,
    DateTime? activityDate,
  }) async {
    if (name.trim().isEmpty) {
      throw const CrmServiceException('Lead name is required.');
    }

    final batch = _firestore.batch();
    batch.update(_leadsRef.doc(existing.id), {
      'name': name.trim(),
      'contactName': contactName.trim(),
      'company': company.trim(),
      'email': email.trim().toLowerCase(),
      'phone': phone.trim(),
      'leadStatus': leadStatus.key,
      'rating': rating.key,
      'priority': priority,
      'expectedRevenue': expectedRevenue,
      'probability': probability,
      'leadSource': leadSource,
      'assignedTo': assignedTo,
      'assignedToName': assignedToName,
      'description': description.trim(),
      'notes': notes.trim(),
      'expectedClosing':
          expectedClosing != null ? Timestamp.fromDate(expectedClosing) : null,
      'activityDate':
          activityDate != null ? Timestamp.fromDate(activityDate) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (existing.leadStatus != leadStatus) {
      batch.set(_chatterRef.doc(), {
        'leadId': existing.id,
        'type': 'status_change',
        'content':
            'Status changed from ${existing.leadStatus.label} to ${leadStatus.label}',
        'senderId': actor.uid,
        'senderName': actor.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
  }

  Future<void> moveLeadStage({
    required CrmLead lead,
    required CrmStage targetStage,
    required AppUser actor,
    double? budgetAmount,
    double? advanceAmount,
    double? balanceAmount,
    String? reason,
  }) async {
    final currentLower = lead.stageName.trim().toLowerCase();
    final lowerName = targetStage.name.trim().toLowerCase();
    final isWon = lowerName == 'won';
    final isLostStage = lowerName == 'lost' || lowerName.contains('lost');
    final isAdvancedStage = lowerName == 'advanced' || lowerName == 'advance';
    final isCompletedStage = lowerName == 'completed';

    if (actor.role == UserRole.bdm) {
      final validWonToAdv = currentLower == 'won' && isAdvancedStage;
      final validAdvToComp =
          (currentLower == 'advanced' || currentLower == 'advance') &&
              isCompletedStage;
      if (!validWonToAdv && !validAdvToComp) {
        throw const CrmServiceException(
          'BDM can only move Won leads to Advanced, and Advanced leads to Completed.',
        );
      }
      if (validWonToAdv) {
        if (budgetAmount == null || budgetAmount <= 0) {
          throw const CrmServiceException(
            'A positive Budget Amount is required to move to Advanced.',
          );
        }
        if (advanceAmount == null || advanceAmount <= 0) {
          throw const CrmServiceException(
            'A positive Advance Amount is required to move to Advanced.',
          );
        }
        if (advanceAmount > budgetAmount) {
          throw const CrmServiceException(
            'Advance Amount cannot exceed Budget Amount.',
          );
        }
      }
      if (validAdvToComp && (balanceAmount == null || balanceAmount < 0)) {
        throw const CrmServiceException(
          'A valid Balance Amount is required to move to Completed.',
        );
      }
    }

    final batch = _firestore.batch();

    batch.update(_leadsRef.doc(lead.id), {
      'stageId': targetStage.id,
      'stageName': targetStage.name,
      if (isWon) 'leadStatus': CrmLeadStatus.converted.key,
      if (isWon) 'probability': 100,
      if (isLostStage) 'leadStatus': CrmLeadStatus.unqualified.key,
      if (isLostStage) 'probability': 0,
      if (isLostStage) 'lostReason': 'Moved to ${targetStage.name}',
      if (isAdvancedStage && budgetAmount != null) 'budgetAmount': budgetAmount,
      if (isAdvancedStage && advanceAmount != null) 'isAdvanced': true,
      if (isAdvancedStage && advanceAmount != null)
        'advanceAmount': advanceAmount,
      if (isAdvancedStage) 'advancedAt': FieldValue.serverTimestamp(),
      if (isAdvancedStage) 'advancedBy': actor.uid,
      if (isAdvancedStage) 'advancedByName': actor.name,
      if (isCompletedStage) 'isCompleted': true,
      if (isCompletedStage && balanceAmount != null)
        'balanceAmount': balanceAmount,
      if (isCompletedStage) 'completedAt': FieldValue.serverTimestamp(),
      if (isCompletedStage) 'completedBy': actor.uid,
      if (isCompletedStage) 'completedByName': actor.name,
      if (isAdvancedStage || isCompletedStage)
        'leadStatus': CrmLeadStatus.converted.key,
      if (isCompletedStage) 'probability': 100,
      'isLost': isLostStage,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final trimmedReason = reason?.trim() ?? '';
    final suffix = (isAdvancedStage && advanceAmount != null)
        ? ' (${budgetAmount != null ? 'Budget: ₹${budgetAmount.toStringAsFixed(2)}, ' : ''}Advance Amount: ₹${advanceAmount.toStringAsFixed(2)})'
        : (isCompletedStage && balanceAmount != null)
            ? ' (Balance Amount: ₹${balanceAmount.toStringAsFixed(2)})'
            : '';
    final reasonSuffix =
        trimmedReason.isNotEmpty ? '\nReason: $trimmedReason' : '';
    batch.set(_chatterRef.doc(), {
      'leadId': lead.id,
      'type': 'stage_change',
      'content':
          'Stage moved from ${lead.stageName} to ${targetStage.name}$suffix$reasonSuffix',
      'oldStage': lead.stageName,
      'newStage': targetStage.name,
      if (trimmedReason.isNotEmpty) 'reason': trimmedReason,
      'senderId': actor.uid,
      'senderName': actor.name,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> markLeadLost({
    required CrmLead lead,
    required String reason,
    required AppUser actor,
  }) async {
    final stagesSnap = await _stagesRef.get();
    CrmStage? lostStage;
    for (final doc in stagesSnap.docs) {
      final s = CrmStage.fromFirestore(doc);
      if (s.name.trim().toLowerCase() == 'lost') {
        lostStage = s;
        break;
      }
    }

    final batch = _firestore.batch();
    batch.update(_leadsRef.doc(lead.id), {
      if (lostStage != null) 'stageId': lostStage.id,
      if (lostStage != null) 'stageName': lostStage.name,
      'isLost': true,
      'lostReason': reason.trim(),
      'leadStatus': CrmLeadStatus.unqualified.key,
      'probability': 0,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    batch.set(_chatterRef.doc(), {
      'leadId': lead.id,
      'type': 'status_change',
      'content': 'Marked as Lost: ${reason.trim()}',
      'senderId': actor.uid,
      'senderName': actor.name,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> addChatterItem({
    required String leadId,
    required String type,
    required String content,
    required AppUser sender,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) {
      throw const CrmServiceException('Message cannot be empty.');
    }

    await _chatterRef.add({
      'leadId': leadId,
      'type': type,
      'content': trimmed,
      'senderId': sender.uid,
      'senderName': sender.name,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> scheduleLeadActivity({
    required String leadId,
    required String activityType,
    required String subject,
    required DateTime dueDateTime,
    required String dueFormatted,
    required String notes,
    required AppUser actor,
  }) async {
    final trimmedSubject = subject.trim();
    if (trimmedSubject.isEmpty) {
      throw const CrmServiceException('Activity subject is required.');
    }

    final batch = _firestore.batch();
    batch.update(_leadsRef.doc(leadId), {
      'activityDate': Timestamp.fromDate(dueDateTime),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    final noteSuffix = notes.trim().isNotEmpty ? ' — ${notes.trim()}' : '';
    batch.set(_chatterRef.doc(), {
      'leadId': leadId,
      'type': 'activity_log',
      'content':
          'Scheduled $activityType: $trimmedSubject ($dueFormatted)$noteSuffix',
      'senderId': actor.uid,
      'senderName': actor.name,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> deleteLead(String leadId) async {
    final chatterSnap =
        await _chatterRef.where('leadId', isEqualTo: leadId).limit(400).get();
    final batch = _firestore.batch();
    for (final doc in chatterSnap.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(_leadsRef.doc(leadId));
    await batch.commit();
  }
}
