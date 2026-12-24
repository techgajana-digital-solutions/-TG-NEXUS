import 'package:cloud_firestore/cloud_firestore.dart';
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
      await _projectsRef.doc(existingId).update(payload);
    } else {
      await _projectsRef.add({
        ...payload,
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
