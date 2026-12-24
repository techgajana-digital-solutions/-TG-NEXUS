import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class BillingLineItem {
  const BillingLineItem({
    required this.description,
    required this.quantity,
    required this.rate,
  });

  final String description;
  final double quantity;
  final double rate;

  double get amount => quantity * rate;

  Map<String, dynamic> toMap() => {
        'description': description.trim(),
        'quantity': quantity,
        'rate': rate,
        'amount': amount,
      };

  factory BillingLineItem.fromMap(Map<String, dynamic> map) {
    return BillingLineItem(
      description: (map['description'] as String?) ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1.0,
      rate: (map['rate'] as num?)?.toDouble() ?? 0.0,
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
  final String createdBy;
  final String createdByName;
  final DateTime? createdAt;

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
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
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
  final DateTime? createdAt;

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
    this.srsSummary,
    this.srsContent,
    this.srsSubmittedBy,
    this.srsSubmittedAt,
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
  final String? srsSummary;
  final String? srsContent;
  final String? srsSubmittedBy;
  final DateTime? srsSubmittedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get hasSrs =>
      (srsContent != null && srsContent!.trim().isNotEmpty) ||
      status == RequirementStatus.srsSubmitted ||
      status == RequirementStatus.approved;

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
      srsSummary: d['srsSummary'] as String?,
      srsContent: d['srsContent'] as String?,
      srsSubmittedBy: d['srsSubmittedBy'] as String?,
      srsSubmittedAt: (d['srsSubmittedAt'] as Timestamp?)?.toDate(),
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
      createdBy: (d['createdBy'] as String?) ?? '',
      createdByName: (d['createdByName'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
