import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class BillingLineItem {
  const BillingLineItem({
    required this.description,
    required this.quantity,
    required this.rate,
    this.unit = 'Project',
  });

  final String description;
  final double quantity;
  final double rate;
  final String unit;

  double get amount => quantity * rate;

  String get formattedQty {
    final q = quantity % 1 == 0
        ? quantity.toStringAsFixed(0)
        : quantity.toString();
    final u = unit.trim().isEmpty ? 'Project' : unit.trim();
    return '$q $u';
  }

  Map<String, dynamic> toMap() => {
        'description': description.trim(),
        'quantity': quantity,
        'rate': rate,
        'unit': unit.trim().isEmpty ? 'Project' : unit.trim(),
        'amount': amount,
      };

  factory BillingLineItem.fromMap(Map<String, dynamic> map) {
    final rawUnit = ((map['unit'] as String?) ?? '').trim();
    return BillingLineItem(
      description: (map['description'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1.0,
      rate: (map['rate'] as num?)?.toDouble() ?? 0.0,
      unit: rawUnit.isEmpty ? 'Project' : rawUnit,
    );
  }
}

class BillingTotals {
  const BillingTotals({
    required this.subtotal,
    required this.discount,
    required this.total,
  });

  final double subtotal;
  final double discount;
  final double total;

  static BillingTotals compute(List<BillingLineItem> items, double discount) {
    final sub = items.fold<double>(0.0, (t, item) => t + item.amount);
    final safeDiscount = discount.clamp(0.0, sub);
    return BillingTotals(
      subtotal: sub,
      discount: safeDiscount,
      total: (sub - safeDiscount).clamp(0.0, double.infinity),
    );
  }
}

enum InvoiceStatus {
  draft('draft', 'Draft', Color(0xFF64748B)),
  sent('sent', 'Sent', Color(0xFF2563EB)),
  paid('paid', 'Paid', Color(0xFF059669)),
  overdue('overdue', 'Overdue', Color(0xFFDC2626));

  const InvoiceStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static InvoiceStatus fromKey(String? v) => InvoiceStatus.values
      .firstWhere((s) => s.key == v, orElse: () => InvoiceStatus.draft);
}

class InvoicePaymentEntry {
  const InvoicePaymentEntry({
    required this.label,
    required this.date,
    required this.amount,
  });

  final String label;
  final DateTime date;
  final double amount;

  Map<String, dynamic> toMap() => {
        'label': label,
        'date': Timestamp.fromDate(date),
        'amount': amount,
      };

  factory InvoicePaymentEntry.fromMap(Map<String, dynamic> map) {
    return InvoicePaymentEntry(
      label: (map['label'] as String?) ?? 'Payment',
      date: (map['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class InvoiceRecord {
  const InvoiceRecord({
    required this.id,
    required this.invoiceNumber,
    required this.customerName,
    required this.customerEmail,
    required this.customerPhone,
    required this.customerAddress,
    required this.lineItems,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.status,
    required this.issueDate,
    required this.dueDate,
    required this.notes,
    this.projectTitle = '',
    this.subject = '',
    this.introText = '',
    this.scopeOfWork = '',
    this.paymentTerms = kDefaultQuotationPaymentTerms,
    this.timeline = kDefaultQuotationTimeline,
    this.termsAndConditions = kDefaultQuotationTerms,
    this.cancellationPolicy = kDefaultQuotationCancellationPolicy,
    this.customSections = const [],
    this.scopeSections = const [],
    this.sectionOrder = const [],
    this.payments = const [],
    required this.createdBy,
    required this.createdByName,
    this.createdAt,
    this.updatedAt,
  });

  static const String kDefaultQuotationPaymentTerms =
      '50% advance on order confirmation\n50% on delivery / go-live';
  static const String kDefaultQuotationTimeline =
      'Estimated delivery is 5 Days from receipt of advance and project requirements (product and service data, images and content).';
  static const String kDefaultQuotationTerms =
      'This quotation is valid for 30 days from the date above.\nAll prices are in INR. No GST is charged.\nAny change in scope will be quoted and agreed in writing.';
  static const String kDefaultQuotationCancellationPolicy =
      'The advance amount paid on order confirmation is non-refundable, as work and resources are committed once the order is confirmed.\nIf the client cancels the project after confirmation, the advance amount will not be returned.\nIf the client cancels after work has progressed beyond the advance amount, the balance for the work completed up to the date of cancellation remains payable.\nCancellation requests must be made in writing to Techgajana Pvt. Ltd.';

  static const List<String> kDefaultSectionOrder = [
    'scope',
    'payment',
    'timeline',
    'terms',
    'cancellation',
  ];

  List<String> get resolvedSectionOrder {
    final order = <String>[...sectionOrder];
    for (var i = 0; i < customSections.length; i++) {
      final cs = customSections[i];
      final key = 'custom:${cs.id.isNotEmpty ? cs.id : i}';
      if (!order.contains(key)) {
        // Default new custom tables right after Commercial Summary (index 0)
        order.insert(i.clamp(0, order.length), key);
      }
    }
    for (final k in kDefaultSectionOrder) {
      if (!order.contains(k)) order.add(k);
    }
    return order;
  }

  final String id;
  final String invoiceNumber;
  final String customerName;
  final String customerEmail;
  final String customerPhone;
  final String customerAddress;
  final List<BillingLineItem> lineItems;
  final double subtotal;
  final double discount;
  final double total;
  final InvoiceStatus status;
  final DateTime issueDate;
  final DateTime dueDate;
  final String notes;
  final String projectTitle;
  final String subject;
  final String introText;
  final String scopeOfWork;
  final String paymentTerms;
  final String timeline;
  final String termsAndConditions;
  final String cancellationPolicy;
  final List<QuotationCustomSection> customSections;
  final List<QuotationScopeSection> scopeSections;
  final List<String> sectionOrder;
  final List<InvoicePaymentEntry> payments;
  final String createdBy;

  double get totalReceived =>
      payments.fold<double>(0.0, (acc, p) => acc + p.amount);

  double get remainingBalance =>
      (total - totalReceived).clamp(0.0, double.infinity);
  final String createdByName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory InvoiceRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    final rawItems = (d['lineItems'] as List<dynamic>?) ?? const [];
    return InvoiceRecord(
      id: doc.id,
      invoiceNumber: (d['invoiceNumber'] as String?) ?? '',
      customerName: (d['customerName'] as String?) ?? '',
      customerEmail: (d['customerEmail'] as String?) ?? '',
      customerPhone: (d['customerPhone'] as String?) ?? '',
      customerAddress: (d['customerAddress'] as String?) ?? '',
      lineItems: rawItems
          .whereType<Map<String, dynamic>>()
          .map(BillingLineItem.fromMap)
          .toList(),
      subtotal: (d['subtotal'] as num?)?.toDouble() ?? 0.0,
      discount: (d['discount'] as num?)?.toDouble() ?? 0.0,
      total: (d['total'] as num?)?.toDouble() ?? 0.0,
      status: InvoiceStatus.fromKey(d['status'] as String?),
      issueDate: (d['issueDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      dueDate: (d['dueDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      notes: (d['notes'] as String?) ?? '',
      projectTitle: (d['projectTitle'] as String?) ?? '',
      subject: (d['subject'] as String?) ?? '',
      introText: (d['introText'] as String?) ?? '',
      scopeOfWork: (d['scopeOfWork'] as String?) ?? '',
      paymentTerms: ((d['paymentTerms'] as String?) ?? '').isNotEmpty
          ? (d['paymentTerms'] as String)
          : QuotationRecord.kDefaultQuotationPaymentTerms,
      timeline: ((d['timeline'] as String?) ?? '').isNotEmpty
          ? (d['timeline'] as String)
          : QuotationRecord.kDefaultQuotationTimeline,
      termsAndConditions:
          ((d['termsAndConditions'] as String?) ?? '').isNotEmpty
              ? (d['termsAndConditions'] as String)
              : QuotationRecord.kDefaultQuotationTerms,
      cancellationPolicy:
          ((d['cancellationPolicy'] as String?) ?? '').isNotEmpty
              ? (d['cancellationPolicy'] as String)
              : QuotationRecord.kDefaultQuotationCancellationPolicy,
      customSections: ((d['customSections'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuotationCustomSection.fromMap)
          .toList(),
      scopeSections: ((d['scopeSections'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuotationScopeSection.fromMap)
          .toList(),
      sectionOrder: ((d['sectionOrder'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      payments: ((d['payments'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(InvoicePaymentEntry.fromMap)
          .toList(),
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

enum QuotationStatus {
  pendingAdmin('pending_admin', 'Pending', Color(0xFFD97706)),
  accepted('accepted', 'Approved', Color(0xFF059669)),
  rejected('rejected', 'Rejected', Color(0xFFDC2626)),
  correctionNeeded(
    'correction_needed',
    'Corrections Needed',
    Color(0xFFEA580C),
  ),
  sentToClient('sent_to_client', 'Approved', Color(0xFF059669)),
  draft('draft', 'Draft', Color(0xFF64748B)),
  sent('sent', 'Sent', Color(0xFF2563EB)),
  expired('expired', 'Expired', Color(0xFFD97706));

  const QuotationStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static QuotationStatus fromKey(String? v) => QuotationStatus.values
      .firstWhere((s) => s.key == v, orElse: () => QuotationStatus.pendingAdmin);
}

class QuotationScopeSection {
  const QuotationScopeSection({
    required this.heading,
    required this.points,
  });

  final String heading;
  final List<String> points;

  Map<String, dynamic> toMap() => {
        'heading': heading,
        'points': points,
      };

  factory QuotationScopeSection.fromMap(Map<String, dynamic> map) {
    return QuotationScopeSection(
      heading: (map['heading'] as String?) ?? '',
      points: ((map['points'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class QuotationCustomSection {
  const QuotationCustomSection({
    this.id = '',
    required this.heading,
    this.description = '',
    required this.columns,
    required this.rows,
  });

  final String id;
  final String heading;
  final String description;
  final List<String> columns;
  final List<List<String>> rows;

  Map<String, dynamic> toMap() => {
        'id': id,
        'heading': heading,
        'description': description,
        'columns': columns,
        'rows': rows.map((r) => {'cells': r}).toList(),
      };

  factory QuotationCustomSection.fromMap(Map<String, dynamic> map) {
    final cols = ((map['columns'] as List<dynamic>?) ?? const [])
        .map((e) => e.toString())
        .toList();
    final rawRows = (map['rows'] as List<dynamic>?) ?? const [];
    final parsedRows = <List<String>>[];
    for (final r in rawRows) {
      if (r is Map<String, dynamic>) {
        final cells = ((r['cells'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList();
        parsedRows.add(cells);
      } else if (r is List) {
        parsedRows.add(r.map((e) => e.toString()).toList());
      }
    }
    return QuotationCustomSection(
      id: (map['id'] as String?) ?? '',
      heading: (map['heading'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      columns: cols,
      rows: parsedRows,
    );
  }
}

class QuotationRecord {
  const QuotationRecord({
    required this.id,
    required this.quotationNumber,
    required this.customerName,
    required this.customerEmail,
    required this.customerPhone,
    required this.customerAddress,
    required this.lineItems,
    required this.subtotal,
    required this.discount,
    required this.total,
    required this.status,
    required this.issueDate,
    required this.validUntil,
    required this.notes,
    this.projectTitle = '',
    this.subject = '',
    this.introText = '',
    this.scopeOfWork = '',
    this.paymentTerms = kDefaultQuotationPaymentTerms,
    this.timeline = kDefaultQuotationTimeline,
    this.termsAndConditions = kDefaultQuotationTerms,
    this.cancellationPolicy = kDefaultQuotationCancellationPolicy,
    this.customSections = const [],
    this.scopeSections = const [],
    this.sectionOrder = const [],
    required this.createdBy,
    required this.createdByName,
    this.createdAt,
    this.sentToClientByName = '',
    this.sentToClientAt,
    this.correctionNote = '',
    this.correctionByName = '',
    this.correctionAt,
    this.correctionCompletedAt,
  });

  bool get isSentToClient =>
      status == QuotationStatus.sentToClient || sentToClientAt != null;

  static const String kDefaultQuotationPaymentTerms =
      '50% advance on order confirmation\n50% on delivery / go-live';
  static const String kDefaultQuotationTimeline =
      'Estimated delivery is 5 Days from receipt of advance and project requirements (product and service data, images and content).';
  static const String kDefaultQuotationTerms =
      'This quotation is valid for 30 days from the date above.\nAll prices are in INR. No GST is charged.\nAny change in scope will be quoted and agreed in writing.';
  static const String kDefaultQuotationCancellationPolicy =
      'The advance amount paid on order confirmation is non-refundable, as work and resources are committed once the order is confirmed.\nIf the client cancels the project after confirmation, the advance amount will not be returned.\nIf the client cancels after work has progressed beyond the advance amount, the balance for the work completed up to the date of cancellation remains payable.\nCancellation requests must be made in writing to Techgajana Pvt. Ltd.';

  static const List<String> kDefaultSectionOrder = [
    'scope',
    'payment',
    'timeline',
    'terms',
    'cancellation',
  ];

  List<String> get resolvedSectionOrder {
    final order = <String>[...sectionOrder];
    for (var i = 0; i < customSections.length; i++) {
      final cs = customSections[i];
      final key = 'custom:${cs.id.isNotEmpty ? cs.id : i}';
      if (!order.contains(key)) {
        // Default new custom tables right after Commercial Summary (index 0)
        order.insert(i.clamp(0, order.length), key);
      }
    }
    for (final k in kDefaultSectionOrder) {
      if (!order.contains(k)) order.add(k);
    }
    return order;
  }

  final String id;
  final String quotationNumber;
  final String customerName;
  final String customerEmail;
  final String customerPhone;
  final String customerAddress;
  final List<BillingLineItem> lineItems;
  final double subtotal;
  final double discount;
  final double total;
  final QuotationStatus status;
  final DateTime issueDate;
  final DateTime validUntil;
  final String notes;
  final String projectTitle;
  final String subject;
  final String introText;
  final String scopeOfWork;
  final String paymentTerms;
  final String timeline;
  final String termsAndConditions;
  final String cancellationPolicy;
  final List<QuotationCustomSection> customSections;
  final List<QuotationScopeSection> scopeSections;
  final List<String> sectionOrder;
  final String createdBy;
  final String createdByName;
  final DateTime? createdAt;
  final String sentToClientByName;
  final DateTime? sentToClientAt;
  final String correctionNote;
  final String correctionByName;
  final DateTime? correctionAt;
  final DateTime? correctionCompletedAt;

  factory QuotationRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    final rawItems = (d['lineItems'] as List<dynamic>?) ?? const [];
    return QuotationRecord(
      id: doc.id,
      quotationNumber: (d['quotationNumber'] as String?) ?? '',
      customerName: (d['customerName'] as String?) ?? '',
      customerEmail: (d['customerEmail'] as String?) ?? '',
      customerPhone: (d['customerPhone'] as String?) ?? '',
      customerAddress: (d['customerAddress'] as String?) ?? '',
      lineItems: rawItems
          .whereType<Map<String, dynamic>>()
          .map(BillingLineItem.fromMap)
          .toList(),
      subtotal: (d['subtotal'] as num?)?.toDouble() ?? 0.0,
      discount: (d['discount'] as num?)?.toDouble() ?? 0.0,
      total: (d['total'] as num?)?.toDouble() ?? 0.0,
      status: QuotationStatus.fromKey(d['status'] as String?),
      issueDate: (d['issueDate'] as Timestamp?)?.toDate() ?? DateTime.now(),
      validUntil: (d['validUntil'] as Timestamp?)?.toDate() ?? DateTime.now(),
      notes: (d['notes'] as String?) ?? '',
      projectTitle: (d['projectTitle'] as String?) ?? '',
      subject: (d['subject'] as String?) ?? '',
      introText: (d['introText'] as String?) ?? '',
      scopeOfWork: (d['scopeOfWork'] as String?) ?? '',
      paymentTerms: ((d['paymentTerms'] as String?) ?? '').isNotEmpty
          ? (d['paymentTerms'] as String)
          : QuotationRecord.kDefaultQuotationPaymentTerms,
      timeline: ((d['timeline'] as String?) ?? '').isNotEmpty
          ? (d['timeline'] as String)
          : QuotationRecord.kDefaultQuotationTimeline,
      termsAndConditions:
          ((d['termsAndConditions'] as String?) ?? '').isNotEmpty
              ? (d['termsAndConditions'] as String)
              : QuotationRecord.kDefaultQuotationTerms,
      cancellationPolicy:
          ((d['cancellationPolicy'] as String?) ?? '').isNotEmpty
              ? (d['cancellationPolicy'] as String)
              : QuotationRecord.kDefaultQuotationCancellationPolicy,
      customSections: ((d['customSections'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuotationCustomSection.fromMap)
          .toList(),
      scopeSections: ((d['scopeSections'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuotationScopeSection.fromMap)
          .toList(),
      sectionOrder: ((d['sectionOrder'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      sentToClientByName: (d['sentToClientByName'] as String?) ?? '',
      sentToClientAt: (d['sentToClientAt'] as Timestamp?)?.toDate(),
      correctionNote: (d['correctionNote'] as String?) ?? '',
      correctionByName: (d['correctionByName'] as String?) ?? '',
      correctionAt: (d['correctionAt'] as Timestamp?)?.toDate(),
      correctionCompletedAt:
          (d['correctionCompletedAt'] as Timestamp?)?.toDate(),
    );
  }
}

enum ProjectStatus {
  planning('planning', 'Planning', Color(0xFF0284C7)),
  inProgress('in_progress', 'In Progress', Color(0xFF4F46E5)),
  onHold('on_hold', 'On Hold', Color(0xFFD97706)),
  completed('completed', 'Completed', Color(0xFF059669));

  const ProjectStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static ProjectStatus fromKey(String? v) => ProjectStatus.values
      .firstWhere((s) => s.key == v, orElse: () => ProjectStatus.planning);
}

class ProjectRecord {
  const ProjectRecord({
    required this.id,
    required this.name,
    required this.clientName,
    required this.clientEmail,
    required this.clientPhone,
    required this.status,
    required this.budget,
    required this.description,
    required this.createdBy,
    required this.createdByName,
    this.requirementId,
    this.requirementTitle,
    this.startDate,
    this.targetEndDate,
    this.assignedDeveloperIds = const [],
    this.activityHistory = const [],
    this.createdAt,
  });

  final String id;
  final String name;
  final String clientName;
  final String clientEmail;
  final String clientPhone;
  final ProjectStatus status;
  final double budget;
  final String description;
  final String createdBy;
  final String createdByName;
  final String? requirementId;
  final String? requirementTitle;
  final DateTime? startDate;
  final DateTime? targetEndDate;
  final List<String> assignedDeveloperIds;
  final List<ModuleHistoryEntry> activityHistory;
  final DateTime? createdAt;

  ProjectStatus effectiveStatus(List<ProjectModuleRecord> projectModules) {
    if (status == ProjectStatus.onHold) return status;
    if (projectModules.isNotEmpty &&
        projectModules.every((m) => m.status == ProjectModuleStatus.approved)) {
      return ProjectStatus.completed;
    }
    return status;
  }

  factory ProjectRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    return ProjectRecord(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      clientName: (d['clientName'] as String?) ?? '',
      clientEmail: (d['clientEmail'] as String?) ?? '',
      clientPhone: (d['clientPhone'] as String?) ?? '',
      status: ProjectStatus.fromKey(d['status'] as String?),
      budget: (d['budget'] as num?)?.toDouble() ?? 0.0,
      description: (d['description'] as String?) ?? '',
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      requirementId: d['requirementId'] as String?,
      requirementTitle: d['requirementTitle'] as String?,
      startDate: (d['startDate'] as Timestamp?)?.toDate(),
      targetEndDate: (d['targetEndDate'] as Timestamp?)?.toDate(),
      assignedDeveloperIds: ((d['assignedDeveloperIds'] as List<dynamic>?) ??
              const [])
          .map((e) => e.toString())
          .toList(),
      activityHistory: ((d['activityHistory'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ModuleHistoryEntry.fromMap)
          .toList(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

enum RequirementStatus {
  submittedToPm('submitted_to_pm', 'Submitted to PM', Color(0xFF2563EB)),
  inReview('in_review', 'PM Reviewing', Color(0xFFD97706)),
  srsSubmitted('srs_submitted', 'SRS Returned', Color(0xFF7C3AED)),
  approved('approved', 'Approved', Color(0xFF059669));

  const RequirementStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static RequirementStatus fromKey(String? v) =>
      RequirementStatus.values.firstWhere(
        (s) => s.key == v,
        orElse: () => RequirementStatus.submittedToPm,
      );
}

class RequirementRecord {
  const RequirementRecord({
    required this.id,
    required this.title,
    required this.clientName,
    required this.clientEmail,
    required this.clientPhone,
    required this.companyName,
    required this.description,
    required this.scope,
    required this.status,
    required this.createdBy,
    required this.createdByName,
    this.projectId,
    this.projectName,
    this.targetDepartment = 'tech',
    this.srsSummary,
    this.srsContent,
    this.srsDraftSummary,
    this.srsDraftContent,
    this.srsSubmittedBy,
    this.srsSubmittedAt,
    this.history = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String clientName;
  final String clientEmail;
  final String clientPhone;
  final String companyName;
  final String description;
  final String scope;
  final RequirementStatus status;
  final String createdBy;
  final String createdByName;
  final String? projectId;
  final String? projectName;
  final String targetDepartment;
  final String? srsSummary;
  final String? srsContent;
  final String? srsDraftSummary;
  final String? srsDraftContent;
  final String? srsSubmittedBy;
  final DateTime? srsSubmittedAt;
  final List<ModuleHistoryEntry> history;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get hasSrs =>
      (srsContent != null && srsContent!.trim().isNotEmpty) ||
      status == RequirementStatus.srsSubmitted ||
      status == RequirementStatus.approved;

  bool get hasDraftSrs =>
      (srsDraftContent != null && srsDraftContent!.trim().isNotEmpty) ||
      (srsDraftSummary != null && srsDraftSummary!.trim().isNotEmpty);

  factory RequirementRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    return RequirementRecord(
      id: doc.id,
      title: (d['title'] as String?) ?? '',
      clientName: (d['clientName'] as String?) ?? '',
      clientEmail: (d['clientEmail'] as String?) ?? '',
      clientPhone: (d['clientPhone'] as String?) ?? '',
      companyName: (d['companyName'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      scope: (d['scope'] as String?) ?? '',
      status: RequirementStatus.fromKey(d['status'] as String?),
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      projectId: d['projectId'] as String?,
      projectName: d['projectName'] as String?,
      targetDepartment: (d['targetDepartment'] as String?) ?? 'tech',
      srsSummary: d['srsSummary'] as String?,
      srsContent: d['srsContent'] as String?,
      srsDraftSummary: d['srsDraftSummary'] as String?,
      srsDraftContent: d['srsDraftContent'] as String?,
      srsSubmittedBy: d['srsSubmittedBy'] as String?,
      srsSubmittedAt: (d['srsSubmittedAt'] as Timestamp?)?.toDate(),
      history: ((d['history'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ModuleHistoryEntry.fromMap)
          .toList(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

enum ProjectModuleStatus {
  assigned('assigned', 'Assigned', Color(0xFF0284C7)),
  inProgress('in_progress', 'In Progress', Color(0xFF4F46E5)),
  submitted('submitted', 'Pending Review', Color(0xFFD97706)),
  correctionNeeded('correction_needed', 'Corrections Needed', Color(0xFFDC2626)),
  approved('approved', 'Approved', Color(0xFF059669));

  const ProjectModuleStatus(this.key, this.label, this.color);
  final String key;
  final String label;
  final Color color;

  static ProjectModuleStatus fromKey(String? v) =>
      ProjectModuleStatus.values.firstWhere(
        (s) => s.key == v,
        orElse: () => ProjectModuleStatus.assigned,
      );
}

class ModuleHistoryEntry {
  const ModuleHistoryEntry({
    required this.action,
    required this.actorId,
    required this.actorName,
    required this.actorRole,
    required this.note,
    required this.timestamp,
  });

  final String action;
  final String actorId;
  final String actorName;
  final String actorRole;
  final String note;
  final DateTime timestamp;

  Map<String, dynamic> toMap() => {
        'action': action,
        'actorId': actorId,
        'actorName': actorName,
        'actorRole': actorRole,
        'note': note,
        'timestamp': Timestamp.fromDate(timestamp),
      };

  factory ModuleHistoryEntry.fromMap(Map<String, dynamic> map) {
    final ts = map['timestamp'];
    DateTime dt = DateTime.now();
    if (ts is Timestamp) {
      dt = ts.toDate();
    } else if (ts is DateTime) {
      dt = ts;
    }
    return ModuleHistoryEntry(
      action: (map['action'] as String?) ?? '',
      actorId: (map['actorId'] as String?) ?? '',
      actorName: (map['actorName'] as String?) ?? '',
      actorRole: (map['actorRole'] as String?) ?? '',
      note: (map['note'] as String?) ?? '',
      timestamp: dt,
    );
  }
}

class ProjectModuleRecord {
  const ProjectModuleRecord({
    required this.id,
    required this.projectId,
    required this.projectName,
    required this.clientName,
    required this.title,
    required this.description,
    required this.instructions,
    required this.assignedDeveloperId,
    required this.assignedDeveloperName,
    required this.status,
    required this.progressPercent,
    required this.createdBy,
    required this.createdByName,
    this.deadline,
    this.submissionNotes = '',
    this.submittedAt,
    this.correctionNotes = '',
    this.correctionRequestedBy = '',
    this.correctionRequestedByName = '',
    this.correctionRequestedAt,
    this.approvedBy = '',
    this.approvedByName = '',
    this.approvedAt,
    this.approvalNotes = '',
    this.developerRating,
    this.history = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String projectId;
  final String projectName;
  final String clientName;
  final String title;
  final String description;
  final String instructions;
  final String assignedDeveloperId;
  final String assignedDeveloperName;
  final ProjectModuleStatus status;
  final int progressPercent;
  final String createdBy;
  final String createdByName;
  final DateTime? deadline;
  final String submissionNotes;
  final DateTime? submittedAt;
  final String correctionNotes;
  final String correctionRequestedBy;
  final String correctionRequestedByName;
  final DateTime? correctionRequestedAt;
  final String approvedBy;
  final String approvedByName;
  final DateTime? approvedAt;
  final String approvalNotes;
  final int? developerRating;
  final List<ModuleHistoryEntry> history;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get displayStatusLabel =>
      (assignedDeveloperId.trim().isEmpty &&
              status == ProjectModuleStatus.assigned)
          ? 'Unassigned'
          : status.label;

  Color get displayStatusColor =>
      (assignedDeveloperId.trim().isEmpty &&
              status == ProjectModuleStatus.assigned)
          ? const Color(0xFF64748B)
          : status.color;

  List<String> get requirementPoints => description
      .split('\n')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  String get effectiveApprovalNotes {
    if (approvalNotes.trim().isNotEmpty) return approvalNotes.trim();
    for (final h in history.reversed) {
      if (h.action.toLowerCase().contains('approved') &&
          h.note.trim().isNotEmpty) {
        return h.note.trim();
      }
    }
    return '';
  }

  factory ProjectModuleRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    return ProjectModuleRecord(
      id: doc.id,
      projectId: (d['projectId'] as String?) ?? '',
      projectName: (d['projectName'] as String?) ?? '',
      clientName: (d['clientName'] as String?) ?? '',
      title: (d['title'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      instructions: (d['instructions'] as String?) ?? '',
      assignedDeveloperId: (d['assignedDeveloperId'] as String?) ?? '',
      assignedDeveloperName: (d['assignedDeveloperName'] as String?) ?? '',
      status: ProjectModuleStatus.fromKey(d['status'] as String?),
      progressPercent: (d['progressPercent'] as num?)?.toInt() ?? 0,
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      deadline: (d['deadline'] as Timestamp?)?.toDate(),
      submissionNotes: (d['submissionNotes'] as String?) ?? '',
      submittedAt: (d['submittedAt'] as Timestamp?)?.toDate(),
      correctionNotes: (d['correctionNotes'] as String?) ?? '',
      correctionRequestedBy: (d['correctionRequestedBy'] as String?) ?? '',
      correctionRequestedByName:
          (d['correctionRequestedByName'] as String?) ?? '',
      correctionRequestedAt:
          (d['correctionRequestedAt'] as Timestamp?)?.toDate(),
      approvedBy: (d['approvedBy'] as String?) ?? '',
      approvedByName: (d['approvedByName'] as String?) ?? '',
      approvedAt: (d['approvedAt'] as Timestamp?)?.toDate(),
      approvalNotes: (d['approvalNotes'] as String?) ?? '',
      developerRating: (d['developerRating'] as num?)?.toInt(),
      history: ((d['history'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ModuleHistoryEntry.fromMap)
          .toList(),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (d['updatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

class ContactRecord {
  const ContactRecord({
    required this.id,
    required this.name,
    required this.company,
    required this.phone,
    required this.email,
    required this.address,
    required this.designation,
    required this.notes,
    this.projectTitle = '',
    this.subject = '',
    this.introText = '',
    this.scopeOfWork = '',
    this.paymentTerms = kDefaultQuotationPaymentTerms,
    this.timeline = kDefaultQuotationTimeline,
    this.termsAndConditions = kDefaultQuotationTerms,
    this.cancellationPolicy = kDefaultQuotationCancellationPolicy,
    this.customSections = const [],
    this.scopeSections = const [],
    this.sectionOrder = const [],
    required this.createdBy,
    required this.createdByName,
    this.createdAt,
  });

  static const String kDefaultQuotationPaymentTerms =
      '50% advance on order confirmation\n50% on delivery / go-live';
  static const String kDefaultQuotationTimeline =
      'Estimated delivery is 5 Days from receipt of advance and project requirements (product and service data, images and content).';
  static const String kDefaultQuotationTerms =
      'This quotation is valid for 30 days from the date above.\nAll prices are in INR. No GST is charged.\nAny change in scope will be quoted and agreed in writing.';
  static const String kDefaultQuotationCancellationPolicy =
      'The advance amount paid on order confirmation is non-refundable, as work and resources are committed once the order is confirmed.\nIf the client cancels the project after confirmation, the advance amount will not be returned.\nIf the client cancels after work has progressed beyond the advance amount, the balance for the work completed up to the date of cancellation remains payable.\nCancellation requests must be made in writing to Techgajana Pvt. Ltd.';

  static const List<String> kDefaultSectionOrder = [
    'scope',
    'payment',
    'timeline',
    'terms',
    'cancellation',
  ];

  List<String> get resolvedSectionOrder {
    final order = <String>[...sectionOrder];
    for (var i = 0; i < customSections.length; i++) {
      final cs = customSections[i];
      final key = 'custom:${cs.id.isNotEmpty ? cs.id : i}';
      if (!order.contains(key)) {
        // Default new custom tables right after Commercial Summary (index 0)
        order.insert(i.clamp(0, order.length), key);
      }
    }
    for (final k in kDefaultSectionOrder) {
      if (!order.contains(k)) order.add(k);
    }
    return order;
  }

  final String id;
  final String name;
  final String company;
  final String phone;
  final String email;
  final String address;
  final String designation;
  final String notes;
  final String projectTitle;
  final String subject;
  final String introText;
  final String scopeOfWork;
  final String paymentTerms;
  final String timeline;
  final String termsAndConditions;
  final String cancellationPolicy;
  final List<QuotationCustomSection> customSections;
  final List<QuotationScopeSection> scopeSections;
  final List<String> sectionOrder;
  final String createdBy;
  final String createdByName;
  final DateTime? createdAt;

  factory ContactRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data() ?? <String, dynamic>{};
    return ContactRecord(
      id: doc.id,
      name: (d['name'] as String?) ?? '',
      company: (d['company'] as String?) ?? '',
      phone: (d['phone'] as String?) ?? '',
      email: (d['email'] as String?) ?? '',
      address: (d['address'] as String?) ?? '',
      designation: (d['designation'] as String?) ?? '',
      notes: (d['notes'] as String?) ?? '',
      projectTitle: (d['projectTitle'] as String?) ?? '',
      subject: (d['subject'] as String?) ?? '',
      introText: (d['introText'] as String?) ?? '',
      scopeOfWork: (d['scopeOfWork'] as String?) ?? '',
      paymentTerms: ((d['paymentTerms'] as String?) ?? '').isNotEmpty
          ? (d['paymentTerms'] as String)
          : QuotationRecord.kDefaultQuotationPaymentTerms,
      timeline: ((d['timeline'] as String?) ?? '').isNotEmpty
          ? (d['timeline'] as String)
          : QuotationRecord.kDefaultQuotationTimeline,
      termsAndConditions:
          ((d['termsAndConditions'] as String?) ?? '').isNotEmpty
              ? (d['termsAndConditions'] as String)
              : QuotationRecord.kDefaultQuotationTerms,
      cancellationPolicy:
          ((d['cancellationPolicy'] as String?) ?? '').isNotEmpty
              ? (d['cancellationPolicy'] as String)
              : QuotationRecord.kDefaultQuotationCancellationPolicy,
      customSections: ((d['customSections'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuotationCustomSection.fromMap)
          .toList(),
      scopeSections: ((d['scopeSections'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(QuotationScopeSection.fromMap)
          .toList(),
      sectionOrder: ((d['sectionOrder'] as List<dynamic>?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
