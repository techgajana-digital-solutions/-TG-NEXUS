import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tg_nexus/core/constants/roles.dart';
import 'package:tg_nexus/models/app_user.dart';
import 'package:tg_nexus/models/bdm_models.dart';

class BdmServiceException implements Exception {
  const BdmServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class BdmService {
  BdmService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _invoicesRef =>
      _firestore.collection('invoices');
  CollectionReference<Map<String, dynamic>> get _quotationsRef =>
      _firestore.collection('quotations');
  CollectionReference<Map<String, dynamic>> get _projectsRef =>
      _firestore.collection('projects');
  CollectionReference<Map<String, dynamic>> get _requirementsRef =>
      _firestore.collection('requirements');
  CollectionReference<Map<String, dynamic>> get _contactsRef =>
      _firestore.collection('contacts');
  CollectionReference<Map<String, dynamic>> get _modulesRef =>
      _firestore.collection('project_modules');
  CollectionReference<Map<String, dynamic>> get _invoiceUnitsRef =>
      _firestore.collection('invoice_units');

  static const List<String> defaultInvoiceUnits = ['Project', 'Services'];

  Stream<List<String>> watchInvoiceUnits() {
    return _invoiceUnitsRef
        .orderBy('name')
        .snapshots()
        .map((snap) {
          final seen = <String>{
            for (final d in defaultInvoiceUnits) d.toLowerCase(),
          };
          final out = <String>[...defaultInvoiceUnits];
          for (final doc in snap.docs) {
            final name = ((doc.data()['name'] as String?) ?? '').trim();
            if (name.isNotEmpty && seen.add(name.toLowerCase())) {
              out.add(name);
            }
          }
          return out;
        })
        .handleError((_) {});
  }

  Future<String> addInvoiceUnit(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const BdmServiceException('Unit name is required.');
    }
    if (trimmed.length > 40) {
      throw const BdmServiceException(
        'Unit name must be 40 characters or less.',
      );
    }
    for (final def in defaultInvoiceUnits) {
      if (def.toLowerCase() == trimmed.toLowerCase()) {
        return def;
      }
    }
    final key = trimmed.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final docId = key.replaceAll(RegExp(r'^_+|_+$'), '');
    await _invoiceUnitsRef.doc(docId.isEmpty ? trimmed : docId).set({
      'name': trimmed,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return trimmed;
  }

  // ---------- INVOICES ----------
  Stream<List<InvoiceRecord>> watchInvoices() {
    return _invoicesRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(InvoiceRecord.fromFirestore).toList());
  }

  Future<String> _nextDocumentNumber(
    CollectionReference<Map<String, dynamic>> ref,
    String prefix,
    String field,
  ) async {
    final year = DateTime.now().year;
    final snap = await ref.get();
    var maxSeq = 0;
    final regex = RegExp('^$prefix-$year-(\\d+)\$');
    for (final doc in snap.docs) {
      final val = (doc.data()[field] as String?) ?? '';
      final m = regex.firstMatch(val);
      if (m != null) {
        final seq = int.tryParse(m.group(1) ?? '') ?? 0;
        if (seq > maxSeq) maxSeq = seq;
      }
    }
    return '$prefix-$year-${(maxSeq + 1).toString().padLeft(4, '0')}';
  }

  Future<void> saveInvoice({
    String? existingId,
    String? existingNumber,
    required String customerName,
    required String customerEmail,
    required String customerPhone,
    required String customerAddress,
    required List<BillingLineItem> lineItems,
    required double discount,
    required InvoiceStatus status,
    required DateTime issueDate,
    required DateTime dueDate,
    required String notes,
    List<InvoicePaymentEntry> payments = const [],
    required AppUser actor,
  }) async {
    if (customerName.trim().isEmpty) {
      throw const BdmServiceException('Customer name is required.');
    }
    if (lineItems.isEmpty) {
      throw const BdmServiceException('Add at least one line item.');
    }

    final totals = BillingTotals.compute(lineItems, discount);
    final number = existingNumber ??
        await _nextDocumentNumber(_invoicesRef, 'INV', 'invoiceNumber');

    final payload = {
      'invoiceNumber': number,
      'customerName': customerName.trim(),
      'customerEmail': customerEmail.trim().toLowerCase(),
      'customerPhone': customerPhone.trim(),
      'customerAddress': customerAddress.trim(),
      'lineItems': lineItems.map((i) => i.toMap()).toList(),
      'subtotal': totals.subtotal,
      'discount': totals.discount,
      'total': totals.total,
      'status': status.key,
      'issueDate': Timestamp.fromDate(issueDate),
      'dueDate': Timestamp.fromDate(dueDate),
      'notes': notes.trim(),
      'payments': payments.map((p) => p.toMap()).toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _invoicesRef.doc(existingId).update(payload);
    } else {
      await _invoicesRef.add({
        ...payload,
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> deleteInvoice(String id) async {
    await _invoicesRef.doc(id).delete();
  }

  // ---------- QUOTATIONS ----------
  Stream<List<QuotationRecord>> watchQuotations() {
    return _quotationsRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(QuotationRecord.fromFirestore).toList());
  }

  Future<void> saveQuotation({
    String? existingId,
    String? existingNumber,
    required String customerName,
    required String customerEmail,
    required String customerPhone,
    required String customerAddress,
    required List<BillingLineItem> lineItems,
    required double discount,
    required QuotationStatus status,
    required DateTime issueDate,
    required DateTime validUntil,
    required String notes,
    String projectTitle = '',
    String subject = '',
    String introText = '',
    String scopeOfWork = '',
    String paymentTerms = '',
    String timeline = '',
    String termsAndConditions = '',
    String cancellationPolicy = '',
    List<QuotationCustomSection> customSections = const [],
    List<QuotationScopeSection> scopeSections = const [],
    List<String> sectionOrder = const [],
    required AppUser actor,
  }) async {
    if (customerName.trim().isEmpty) {
      throw const BdmServiceException('Customer name is required.');
    }
    if (lineItems.isEmpty) {
      throw const BdmServiceException('Add at least one line item.');
    }

    final totals = BillingTotals.compute(lineItems, discount);
    final number = existingNumber ?? await _nextTgQuotationNumber();

    final payload = {
      'quotationNumber': number,
      'customerName': customerName.trim(),
      'customerEmail': customerEmail.trim().toLowerCase(),
      'customerPhone': customerPhone.trim(),
      'customerAddress': customerAddress.trim(),
      'lineItems': lineItems.map((i) => i.toMap()).toList(),
      'subtotal': totals.subtotal,
      'discount': totals.discount,
      'total': totals.total,
      'status': status.key,
      'issueDate': Timestamp.fromDate(issueDate),
      'validUntil': Timestamp.fromDate(validUntil),
      'notes': notes.trim(),
      'projectTitle': projectTitle.trim(),
      'subject': subject.trim(),
      'introText': introText.trim(),
      'scopeOfWork': scopeOfWork.trim(),
      'paymentTerms': paymentTerms.trim(),
      'timeline': timeline.trim(),
      'termsAndConditions': termsAndConditions.trim(),
      'cancellationPolicy': cancellationPolicy.trim(),
      'customSections': customSections.map((s) => s.toMap()).toList(),
      'scopeSections': scopeSections.map((s) => s.toMap()).toList(),
      'sectionOrder': sectionOrder,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _quotationsRef.doc(existingId).update(payload);
    } else {
      await _quotationsRef.add({
        ...payload,
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<String> _nextTgQuotationNumber() async {
    final year = DateTime.now().year;
    final prefix = 'TG/QT/$year/';
    final snap = await _quotationsRef.get();
    var maxSeq = 0;
    for (final doc in snap.docs) {
      final val = doc.data()['quotationNumber'] as String?;
      if (val != null) {
        final parts = val.split('/');
        final last = parts.isNotEmpty ? parts.last : val.split('-').last;
        final n = int.tryParse(last);
        if (n != null && n > maxSeq) maxSeq = n;
      }
    }
    return '$prefix${(maxSeq + 1).toString().padLeft(3, '0')}';
  }

  Future<void> deleteQuotation(String id) async {
    await _quotationsRef.doc(id).delete();
  }

  Future<void> reviewQuotation({
    required QuotationRecord quotation,
    required bool accepted,
    required AppUser admin,
    String? rejectionReason,
  }) async {
    await _quotationsRef.doc(quotation.id).update({
      'status': accepted
          ? QuotationStatus.accepted.key
          : QuotationStatus.rejected.key,
      'reviewedBy': admin.uid,
      'reviewedByName': admin.name,
      'reviewedAt': FieldValue.serverTimestamp(),
      if (!accepted && (rejectionReason ?? '').trim().isNotEmpty)
        'rejectionReason': rejectionReason!.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> requestQuotationCorrections({
    required QuotationRecord quotation,
    required String correctionNote,
    required AppUser admin,
  }) async {
    final trimmed = correctionNote.trim();
    if (trimmed.isEmpty) {
      throw const BdmServiceException('Please enter correction details.');
    }
    await _quotationsRef.doc(quotation.id).update({
      'status': QuotationStatus.correctionNeeded.key,
      'correctionNote': trimmed,
      'correctionBy': admin.uid,
      'correctionByName': admin.name,
      'correctionAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> completeQuotationCorrections({
    required QuotationRecord quotation,
    required AppUser bdm,
  }) async {
    await _quotationsRef.doc(quotation.id).update({
      'status': QuotationStatus.pendingAdmin.key,
      'correctionCompletedBy': bdm.uid,
      'correctionCompletedByName': bdm.name,
      'correctionCompletedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markQuotationSentToClient({
    required QuotationRecord quotation,
    required AppUser bdm,
  }) async {
    if (quotation.status != QuotationStatus.accepted &&
        quotation.status != QuotationStatus.sentToClient) {
      throw const BdmServiceException(
        'Only Admin-approved quotations can be sent to the client.',
      );
    }
    await _quotationsRef.doc(quotation.id).update({
      'status': QuotationStatus.accepted.key,
      'sentToClientBy': bdm.uid,
      'sentToClientByName': bdm.name,
      'sentToClientAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------- PROJECTS ----------
  Stream<List<ProjectRecord>> watchProjects() {
    return _projectsRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ProjectRecord.fromFirestore).toList());
  }

  Stream<List<ProjectRecord>> watchProjectsForUser(AppUser user) {
    if (user.role == UserRole.developer) {
      return _projectsRef
          .where('assignedDeveloperIds', arrayContains: user.uid)
          .snapshots()
          .map((s) {
        final list = s.docs.map(ProjectRecord.fromFirestore).toList();
        list.sort(
          (a, b) => (b.createdAt ?? DateTime(2000))
              .compareTo(a.createdAt ?? DateTime(2000)),
        );
        return list;
      });
    }
    return watchProjects();
  }

  Future<void> _appendProjectActivity(
    String projectId,
    ModuleHistoryEntry entry,
  ) async {
    try {
      await _projectsRef.doc(projectId).update({
        'activityHistory': FieldValue.arrayUnion([entry.toMap()]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  Future<void> _syncProjectDevelopers(String projectId) async {
    final snap =
        await _modulesRef.where('projectId', isEqualTo: projectId).get();
    final devIds = <String>{};
    for (final doc in snap.docs) {
      final uid = ((doc.data()['assignedDeveloperId'] as String?) ?? '').trim();
      if (uid.isNotEmpty) devIds.add(uid);
    }
    await _projectsRef.doc(projectId).update({
      'assignedDeveloperIds': devIds.toList(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _syncProjectCompletionStatus(
    String projectId,
    AppUser actor,
  ) async {
    final projectDoc = await _projectsRef.doc(projectId).get();
    if (!projectDoc.exists) return;
    final projectData = projectDoc.data();
    if (projectData == null) return;

    final currentStatus = ProjectStatus.fromKey(projectData['status'] as String?);
    if (currentStatus == ProjectStatus.onHold) {
      return;
    }

    final modulesSnap =
        await _modulesRef.where('projectId', isEqualTo: projectId).get();
    if (modulesSnap.docs.isEmpty) return;

    final allApproved = modulesSnap.docs.every(
      (doc) => doc.data()['status'] == ProjectModuleStatus.approved.key,
    );

    if (allApproved && currentStatus != ProjectStatus.completed) {
      await _projectsRef.doc(projectId).update({
        'status': ProjectStatus.completed.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await _appendProjectActivity(
        projectId,
        ModuleHistoryEntry(
          action:
              'Project automatically marked Completed (all modules approved)',
          actorId: actor.uid,
          actorName: actor.name,
          actorRole: actor.role.label,
          note: '',
          timestamp: DateTime.now(),
        ),
      );
    } else if (!allApproved && currentStatus == ProjectStatus.completed) {
      await _projectsRef.doc(projectId).update({
        'status': ProjectStatus.inProgress.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // ---------- PROJECT MODULES ----------
  Stream<List<ProjectModuleRecord>> watchModulesForUser(AppUser user) {
    if (user.role == UserRole.developer) {
      return _modulesRef
          .where('assignedDeveloperId', isEqualTo: user.uid)
          .snapshots()
          .map((s) {
        final list = s.docs.map(ProjectModuleRecord.fromFirestore).toList();
        list.sort((a, b) {
          final aApproved = a.status == ProjectModuleStatus.approved ? 1 : 0;
          final bApproved = b.status == ProjectModuleStatus.approved ? 1 : 0;
          if (aApproved != bApproved) return aApproved.compareTo(bApproved);
          final aTime = a.updatedAt ?? a.createdAt ?? DateTime(2000);
          final bTime = b.updatedAt ?? b.createdAt ?? DateTime(2000);
          return bTime.compareTo(aTime);
        });
        return list;
      });
    }
    return _modulesRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ProjectModuleRecord.fromFirestore).toList());
  }

  Future<void> saveModule({
    String? existingId,
    required ProjectRecord project,
    required String title,
    required String description,
    required String instructions,
    AppUser? developer,
    DateTime? deadline,
    required AppUser actor,
  }) async {
    if (title.trim().isEmpty) {
      throw const BdmServiceException('Module title is required.');
    }

    final hasDeveloper = developer != null && developer.uid.trim().isNotEmpty;
    final devId = hasDeveloper ? developer.uid : '';
    final devName = hasDeveloper ? developer.name : 'Unassigned';

    final now = DateTime.now();
    final entry = ModuleHistoryEntry(
      action: existingId == null
          ? (hasDeveloper
              ? 'Module created & assigned to $devName'
              : 'Module created (Unassigned)')
          : (hasDeveloper
              ? 'Module updated (assigned to $devName)'
              : 'Module updated (Unassigned)'),
      actorId: actor.uid,
      actorName: actor.name,
      actorRole: actor.role.label,
      note: title.trim(),
      timestamp: now,
    );

    final payload = {
      'projectId': project.id,
      'projectName': project.name,
      'clientName': project.clientName,
      'title': title.trim(),
      'description': description.trim(),
      'instructions': instructions.trim(),
      'assignedDeveloperId': devId,
      'assignedDeveloperName': devName,
      'deadline': deadline != null ? Timestamp.fromDate(deadline) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _modulesRef.doc(existingId).update({
        ...payload,
        'history': FieldValue.arrayUnion([entry.toMap()]),
      });
    } else {
      await _modulesRef.add({
        ...payload,
        'status': ProjectModuleStatus.assigned.key,
        'progressPercent': 0,
        'submissionNotes': '',
        'correctionNotes': '',
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'history': [entry.toMap()],
        'createdAt': FieldValue.serverTimestamp(),
      });
    }

    await _syncProjectDevelopers(project.id);
    await _appendProjectActivity(project.id, entry);
    await _syncProjectCompletionStatus(project.id, actor);
  }

  Future<void> deleteModule(ProjectModuleRecord module, AppUser actor) async {
    await _modulesRef.doc(module.id).delete();
    await _syncProjectDevelopers(module.projectId);
    await _appendProjectActivity(
      module.projectId,
      ModuleHistoryEntry(
        action: 'Module deleted: ${module.title}',
        actorId: actor.uid,
        actorName: actor.name,
        actorRole: actor.role.label,
        note: '',
        timestamp: DateTime.now(),
      ),
    );
    await _syncProjectCompletionStatus(module.projectId, actor);
  }

  Future<void> updateDeveloperModule({
    required ProjectModuleRecord module,
    required ProjectModuleStatus nextStatus,
    required int progressPercent,
    required String submissionNotes,
    required AppUser developer,
  }) async {
    if (developer.uid != module.assignedDeveloperId) {
      throw const BdmServiceException(
        'You can only update modules assigned to you.',
      );
    }
    if (nextStatus != ProjectModuleStatus.inProgress &&
        nextStatus != ProjectModuleStatus.submitted) {
      throw const BdmServiceException(
        'Developers can only set In Progress or Submit for Review.',
      );
    }
    if (module.status == ProjectModuleStatus.approved) {
      throw const BdmServiceException(
        'Approved modules cannot be modified.',
      );
    }

    final isResubmit = module.status == ProjectModuleStatus.correctionNeeded &&
        nextStatus == ProjectModuleStatus.submitted;
    final actionLabel = nextStatus == ProjectModuleStatus.submitted
        ? (isResubmit
            ? 'Corrections completed & resubmitted'
            : 'Submitted for PM review')
        : 'Progress updated to $progressPercent%';

    final entry = ModuleHistoryEntry(
      action: actionLabel,
      actorId: developer.uid,
      actorName: developer.name,
      actorRole: developer.role.label,
      note: submissionNotes.trim(),
      timestamp: DateTime.now(),
    );

    final updates = <String, dynamic>{
      'status': nextStatus.key,
      'progressPercent': progressPercent.clamp(0, 100),
      'submissionNotes': submissionNotes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      'history': FieldValue.arrayUnion([entry.toMap()]),
    };
    if (nextStatus == ProjectModuleStatus.submitted) {
      updates['submittedAt'] = FieldValue.serverTimestamp();
    }

    await _modulesRef.doc(module.id).update(updates);
    await _appendProjectActivity(
      module.projectId,
      ModuleHistoryEntry(
        action: '${module.title}: $actionLabel',
        actorId: developer.uid,
        actorName: developer.name,
        actorRole: developer.role.label,
        note: submissionNotes.trim(),
        timestamp: DateTime.now(),
      ),
    );
  }

  Future<void> reviewModule({
    required ProjectModuleRecord module,
    required bool approve,
    required String feedbackNotes,
    int? rating,
    required AppUser pm,
  }) async {
    if (!approve && feedbackNotes.trim().isEmpty) {
      throw const BdmServiceException(
        'Please enter correction instructions for the Developer.',
      );
    }

    final clampedRating =
        (approve && rating != null) ? rating.clamp(1, 5) : null;
    final nextStatus = approve
        ? ProjectModuleStatus.approved
        : ProjectModuleStatus.correctionNeeded;
    final actionLabel = approve
        ? (clampedRating != null
            ? 'Approved module (Rated $clampedRating/5)'
            : 'Approved module')
        : 'Requested corrections';

    final entry = ModuleHistoryEntry(
      action: actionLabel,
      actorId: pm.uid,
      actorName: pm.name,
      actorRole: pm.role.label,
      note: feedbackNotes.trim(),
      timestamp: DateTime.now(),
    );

    final updates = <String, dynamic>{
      'status': nextStatus.key,
      'updatedAt': FieldValue.serverTimestamp(),
      'history': FieldValue.arrayUnion([entry.toMap()]),
    };

    if (approve) {
      updates['progressPercent'] = 100;
      updates['approvedBy'] = pm.uid;
      updates['approvedByName'] = pm.name;
      updates['approvedAt'] = FieldValue.serverTimestamp();
      updates['approvalNotes'] = feedbackNotes.trim();
      if (clampedRating != null) {
        updates['developerRating'] = clampedRating;
      }
    } else {
      updates['correctionNotes'] = feedbackNotes.trim();
      updates['correctionRequestedBy'] = pm.uid;
      updates['correctionRequestedByName'] = pm.name;
      updates['correctionRequestedAt'] = FieldValue.serverTimestamp();
    }

    await _modulesRef.doc(module.id).update(updates);
    await _appendProjectActivity(
      module.projectId,
      ModuleHistoryEntry(
        action: '${module.title}: $actionLabel',
        actorId: pm.uid,
        actorName: pm.name,
        actorRole: pm.role.label,
        note: feedbackNotes.trim(),
        timestamp: DateTime.now(),
      ),
    );
    await _syncProjectCompletionStatus(module.projectId, pm);
  }

  Future<void> saveProject({
    String? existingId,
    required String name,
    required String clientName,
    required String clientEmail,
    required String clientPhone,
    required ProjectStatus status,
    required double budget,
    required String description,
    required AppUser actor,
    String? requirementId,
    String? requirementTitle,
    DateTime? startDate,
    DateTime? targetEndDate,
  }) async {
    if (name.trim().isEmpty || clientName.trim().isEmpty) {
      throw const BdmServiceException(
        'Project name and client name are required.',
      );
    }

    final payload = {
      'name': name.trim(),
      'clientName': clientName.trim(),
      'clientEmail': clientEmail.trim().toLowerCase(),
      'clientPhone': clientPhone.trim(),
      'status': status.key,
      'budget': budget,
      'description': description.trim(),
      'requirementId': requirementId,
      'requirementTitle': requirementTitle,
      'startDate': startDate != null ? Timestamp.fromDate(startDate) : null,
      'targetEndDate':
          targetEndDate != null ? Timestamp.fromDate(targetEndDate) : null,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _projectsRef.doc(existingId).update({
        ...payload,
        'activityHistory': FieldValue.arrayUnion([
          ModuleHistoryEntry(
            action: 'Project updated (${status.label})',
            actorId: actor.uid,
            actorName: actor.name,
            actorRole: actor.role.label,
            note: name.trim(),
            timestamp: DateTime.now(),
          ).toMap(),
        ]),
      });
    } else {
      await _projectsRef.add({
        ...payload,
        'assignedDeveloperIds': const <String>[],
        'activityHistory': [
          ModuleHistoryEntry(
            action: 'Project created (${status.label})',
            actorId: actor.uid,
            actorName: actor.name,
            actorRole: actor.role.label,
            note: name.trim(),
            timestamp: DateTime.now(),
          ).toMap(),
        ],
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> deleteProject(String id) async {
    await _projectsRef.doc(id).delete();
  }

  // ---------- REQUIREMENTS ----------
  Stream<List<RequirementRecord>> watchRequirements() {
    return _requirementsRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(RequirementRecord.fromFirestore).toList());
  }

  Future<void> saveRequirement({
    String? existingId,
    required String title,
    required String clientName,
    required String clientEmail,
    required String clientPhone,
    required String companyName,
    required String description,
    required String scope,
    required AppUser actor,
    String? projectId,
    String? projectName,
    String targetDepartment = 'tech',
  }) async {
    if (title.trim().isEmpty || clientName.trim().isEmpty) {
      throw const BdmServiceException(
        'Requirement title and client name are required.',
      );
    }

    final payload = {
      'title': title.trim(),
      'clientName': clientName.trim(),
      'clientEmail': clientEmail.trim().toLowerCase(),
      'clientPhone': clientPhone.trim(),
      'companyName': companyName.trim(),
      'description': description.trim(),
      'scope': scope.trim(),
      'projectId': projectId,
      'projectName': projectName,
      'targetDepartment': targetDepartment,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _requirementsRef.doc(existingId).update(payload);
    } else {
      await _requirementsRef.add({
        ...payload,
        'status': RequirementStatus.submittedToPm.key,
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> deleteRequirement(String id) async {
    await _requirementsRef.doc(id).delete();
  }

  Future<void> markRequirementInReview({
    required RequirementRecord requirement,
    required AppUser pm,
  }) async {
    if (requirement.status == RequirementStatus.inReview) return;
    final entry = ModuleHistoryEntry(
      action: 'Requirement opened for PM review',
      actorId: pm.uid,
      actorName: pm.name,
      actorRole: pm.role.label,
      note: '',
      timestamp: DateTime.now(),
    );
    await _requirementsRef.doc(requirement.id).update({
      'status': RequirementStatus.inReview.key,
      'history': FieldValue.arrayUnion([entry.toMap()]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> saveSrsDraft({
    required RequirementRecord requirement,
    required String srsSummary,
    required String srsContent,
    required AppUser pm,
  }) async {
    if (srsSummary.trim().isEmpty && srsContent.trim().isEmpty) {
      throw const BdmServiceException(
        'Enter an SRS summary or content before saving a draft.',
      );
    }
    final entry = ModuleHistoryEntry(
      action: 'SRS draft saved',
      actorId: pm.uid,
      actorName: pm.name,
      actorRole: pm.role.label,
      note: srsSummary.trim(),
      timestamp: DateTime.now(),
    );
    await _requirementsRef.doc(requirement.id).update({
      if (requirement.status == RequirementStatus.submittedToPm)
        'status': RequirementStatus.inReview.key,
      'srsDraftSummary': srsSummary.trim(),
      'srsDraftContent': srsContent.trim(),
      'history': FieldValue.arrayUnion([entry.toMap()]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> submitSrs({
    required RequirementRecord requirement,
    required String srsSummary,
    required String srsContent,
    required AppUser pm,
  }) async {
    if (srsContent.trim().isEmpty) {
      throw const BdmServiceException(
        'SRS specification content is required before submitting to BDM.',
      );
    }
    final entry = ModuleHistoryEntry(
      action: 'SRS submitted to BDM (${requirement.createdByName})',
      actorId: pm.uid,
      actorName: pm.name,
      actorRole: pm.role.label,
      note: srsSummary.trim(),
      timestamp: DateTime.now(),
    );
    await _requirementsRef.doc(requirement.id).update({
      'status': RequirementStatus.srsSubmitted.key,
      'srsSummary': srsSummary.trim(),
      'srsContent': srsContent.trim(),
      'srsDraftSummary': srsSummary.trim(),
      'srsDraftContent': srsContent.trim(),
      'srsSubmittedBy': pm.name,
      'srsSubmittedByUid': pm.uid,
      'srsSubmittedAt': FieldValue.serverTimestamp(),
      'history': FieldValue.arrayUnion([entry.toMap()]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------- CONTACTS ----------
  Stream<List<ContactRecord>> watchContacts() {
    return _contactsRef
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((s) => s.docs.map(ContactRecord.fromFirestore).toList());
  }

  Future<void> saveContact({
    String? existingId,
    required String name,
    required String company,
    required String phone,
    required String email,
    required String address,
    required String designation,
    required String notes,
    required AppUser actor,
  }) async {
    final trimmedName = name.trim();
    final trimmedPhone = phone.trim();
    final normalizedEmail = email.trim().toLowerCase();

    if (trimmedName.isEmpty || trimmedPhone.isEmpty) {
      throw const BdmServiceException('Name and phone are required.');
    }

    if (existingId == null) {
      final dupPhone = await _contactsRef
          .where('phone', isEqualTo: trimmedPhone)
          .limit(1)
          .get();
      if (dupPhone.docs.isNotEmpty) {
        throw const BdmServiceException(
          'A contact with this phone number already exists.',
        );
      }
      if (normalizedEmail.isNotEmpty) {
        final dupEmail = await _contactsRef
            .where('email', isEqualTo: normalizedEmail)
            .limit(1)
            .get();
        if (dupEmail.docs.isNotEmpty) {
          throw const BdmServiceException(
            'A contact with this email already exists.',
          );
        }
      }
    }

    final payload = {
      'name': trimmedName,
      'company': company.trim(),
      'phone': trimmedPhone,
      'email': normalizedEmail,
      'address': address.trim(),
      'designation': designation.trim(),
      'notes': notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    if (existingId != null) {
      await _contactsRef.doc(existingId).update(payload);
    } else {
      await _contactsRef.add({
        ...payload,
        'createdBy': actor.uid,
        'createdByName': actor.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> deleteContact(String id) async {
    await _contactsRef.doc(id).delete();
  }
}
