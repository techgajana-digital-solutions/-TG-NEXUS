import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/bdm_models.dart';

class PdfService {
  PdfService._();

  static Future<void> previewInvoice(InvoiceRecord invoice) async {
    final bytes = await _buildDocument(
      docTitle: 'INVOICE',
      docNumber: invoice.invoiceNumber,
      partyHeading: 'BILL TO',
      statusLabel: invoice.status.label,
      issueDate: invoice.issueDate,
      secondaryDateLabel: 'Due Date',
      secondaryDate: invoice.dueDate,
      customerName: invoice.customerName,
      customerEmail: invoice.customerEmail,
      customerPhone: invoice.customerPhone,
      customerAddress: invoice.customerAddress,
      lineItems: invoice.lineItems,
      subtotal: invoice.subtotal,
      discount: invoice.discount,
      total: invoice.total,
      notes: invoice.notes,
    );

    await Printing.layoutPdf(
      name: '${invoice.invoiceNumber}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<Uint8List> buildQuotationPdfBytes(
    QuotationRecord quotation,
  ) =>
      _buildTechgajanaQuotation(quotation);

  static Future<void> previewQuotation(QuotationRecord quotation) async {
    final bytes = await _buildTechgajanaQuotation(quotation);
    final safeFileName = quotation.quotationNumber.replaceAll('/', '-');
    await Printing.layoutPdf(
      name: '$safeFileName.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<pw.Widget> _loadTgLogoWidget() async {
    try {
      final data = await rootBundle.load('assets/images/tg logo.jpeg');
      return pw.ClipRRect(
        horizontalRadius: 6,
        verticalRadius: 6,
        child: pw.Image(
          pw.MemoryImage(data.buffer.asUint8List()),
          width: 48,
          height: 48,
          fit: pw.BoxFit.cover,
        ),
      );
    } catch (_) {
      for (final path in const [
        'assets/images/tg logo.jpeg',
        'public/tg-logo.png',
      ]) {
        final file = File(path);
        if (file.existsSync()) {
          return pw.Image(
            pw.MemoryImage(file.readAsBytesSync()),
            width: 48,
            height: 48,
            fit: pw.BoxFit.cover,
          );
        }
      }
    }
    return _buildTgLogoFallback();
  }

  static pw.Widget _buildTgLogoFallback() {
    const gold = PdfColor.fromInt(0xFFB48436);
    const navy = PdfColor.fromInt(0xFF1E3A8A);
    return pw.SizedBox(
      width: 46,
      height: 46,
      child: pw.Stack(
        alignment: pw.Alignment.center,
        children: [
          pw.CustomPaint(
            size: const PdfPoint(46, 46),
            painter: (canvas, size) {
              final cx = size.x / 2;
              final cy = size.y / 2;
              void drawHex(double r, double strokeWidth, PdfColor color) {
                canvas
                  ..setStrokeColor(color)
                  ..setLineWidth(strokeWidth);
                for (var i = 0; i < 6; i++) {
                  final a = (math.pi / 3) * i - math.pi / 2;
                  final x = cx + r * math.cos(a);
                  final y = cy + r * math.sin(a);
                  if (i == 0) {
                    canvas.moveTo(x, y);
                  } else {
                    canvas.lineTo(x, y);
                  }
                }
                canvas
                  ..closePath()
                  ..strokePath();
              }

              drawHex(21, 1.8, gold);
              drawHex(17.5, 1.0, navy);
            },
          ),
          pw.Text(
            'TG',
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: navy,
            ),
          ),
        ],
      ),
    );
  }

  static Future<Uint8List> _buildTechgajanaQuotation(
    QuotationRecord q,
  ) async {
    final doc = pw.Document();
    final logoWidget = await _loadTgLogoWidget();
    const navy = PdfColor.fromInt(0xFF1E3A8A);
    const ink = PdfColor.fromInt(0xFF0F172A);
    const muted = PdfColor.fromInt(0xFF334155);
    const rule = PdfColor.fromInt(0xFF94A3B8);

    List<String> linesOf(String raw) => raw
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    final projectHeading = q.projectTitle.trim().isNotEmpty
        ? 'QUOTATION – ${q.projectTitle.trim().toUpperCase()}'
        : 'QUOTATION';
    final subjectText = q.subject.trim().isNotEmpty
        ? q.subject.trim()
        : (q.projectTitle.trim().isNotEmpty
            ? 'Quotation for ${q.projectTitle.trim()}'
            : 'Commercial Quotation for ${q.customerName}');
    final introText = q.introText.trim().isNotEmpty
        ? q.introText.trim()
        : 'Thank you for your interest. We are pleased to submit our quotation for ${q.projectTitle.trim().isNotEmpty ? q.projectTitle.trim() : 'your requirements'} for ${q.customerName}.';
    final scopeLines = linesOf(q.scopeOfWork);
    final paymentLines = linesOf(q.paymentTerms);
    final termsLines = linesOf(q.termsAndConditions);
    final cancelLines = linesOf(q.cancellationPolicy);

    pw.Widget bulletItem(String text) => pw.Padding(
          padding: const pw.EdgeInsets.only(left: 14, bottom: 3),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('•  ', style: const pw.TextStyle(fontSize: 10.5)),
              pw.Expanded(
                child: pw.Text(
                  text,
                  style: const pw.TextStyle(fontSize: 10.5, color: ink),
                ),
              ),
            ],
          ),
        );

    pw.Widget sectionTitle(String text) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
          child: pw.Text(
            text,
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
        );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 42, vertical: 36),
        build: (context) => [
          // Company Letterhead
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              logoWidget,
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Center(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      pw.Text(
                        'TECHGAJANA PVT. LTD.',
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: navy,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Thiruvalluvar Street, Near MGR Statue, Villianur, Puducherry – 605110',
                        style: const pw.TextStyle(fontSize: 9.5, color: muted),
                      ),
                      pw.Text(
                        'Email: techgajana@gmail.com • Phone: +91 63826 19604',
                        style: const pw.TextStyle(fontSize: 9.5, color: muted),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 36),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Divider(color: ink, thickness: 0.8),
          pw.SizedBox(height: 8),
          pw.Center(
            child: pw.Text(
              projectHeading,
              style: pw.TextStyle(
                fontSize: 13.5,
                fontWeight: pw.FontWeight.bold,
                color: ink,
              ),
            ),
          ),
          pw.SizedBox(height: 14),
          // To & Quotation Meta
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'To:',
                      style: pw.TextStyle(
                        fontSize: 10.5,
                        fontWeight: pw.FontWeight.bold,
                        color: ink,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      '${q.customerName},',
                      style: const pw.TextStyle(fontSize: 10.5, color: ink),
                    ),
                    if (q.customerAddress.isNotEmpty)
                      pw.Text(
                        q.customerAddress,
                        style: const pw.TextStyle(fontSize: 10.5, color: ink),
                      ),
                    if (q.customerPhone.isNotEmpty)
                      pw.Text(
                        'Phone: ${q.customerPhone}',
                        style: const pw.TextStyle(fontSize: 9.5, color: muted),
                      ),
                    if (q.customerEmail.isNotEmpty)
                      pw.Text(
                        'Email: ${q.customerEmail}',
                        style: const pw.TextStyle(fontSize: 9.5, color: muted),
                      ),
                  ],
                ),
              ),
              pw.SizedBox(width: 24),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.RichText(
                    text: pw.TextSpan(
                      style: const pw.TextStyle(fontSize: 10.5, color: ink),
                      children: [
                        pw.TextSpan(
                          text: 'Quotation No: ',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.TextSpan(text: q.quotationNumber),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.RichText(
                    text: pw.TextSpan(
                      style: const pw.TextStyle(fontSize: 10.5, color: ink),
                      children: [
                        pw.TextSpan(
                          text: 'Date: ',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.TextSpan(text: AppFormatters.longDate(q.issueDate)),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.RichText(
                    text: pw.TextSpan(
                      style: const pw.TextStyle(fontSize: 10.5, color: ink),
                      children: [
                        pw.TextSpan(
                          text: 'Valid Until: ',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.TextSpan(text: AppFormatters.longDate(q.validUntil)),
                      ],
                    ),
                  ),
                  if (q.projectTitle.trim().isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    pw.RichText(
                      text: pw.TextSpan(
                        style: const pw.TextStyle(fontSize: 10.5, color: ink),
                        children: [
                          pw.TextSpan(
                            text: 'Project: ',
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                          ),
                          pw.TextSpan(text: q.projectTitle.trim()),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.RichText(
            text: pw.TextSpan(
              style: const pw.TextStyle(fontSize: 10.5, color: ink),
              children: [
                pw.TextSpan(
                  text: 'Subject: ',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.TextSpan(text: subjectText),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Text('Dear Sir/Madam,', style: const pw.TextStyle(fontSize: 10.5)),
          pw.SizedBox(height: 3),
          pw.Text(introText, style: const pw.TextStyle(fontSize: 10.5)),
          // 1. Commercial Summary
          sectionTitle('1. Commercial Summary'),
          pw.Container(
            decoration: const pw.BoxDecoration(
              border: pw.Border(
                top: pw.BorderSide(color: ink, width: 1),
                bottom: pw.BorderSide(color: ink, width: 1),
              ),
            ),
            child: pw.Column(
              children: [
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      bottom: pw.BorderSide(color: ink, width: 0.8),
                    ),
                  ),
                  child: pw.Row(
                    children: [
                      pw.SizedBox(
                        width: 36,
                        child: pw.Text(
                          'S.No',
                          style: pw.TextStyle(
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Text(
                          'Description',
                          style: pw.TextStyle(
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.SizedBox(
                        width: 110,
                        child: pw.Text(
                          'Amount (INR)',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (var i = 0; i < q.lineItems.length; i++)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 5,
                    ),
                    child: pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 36,
                          child: pw.Text(
                            '${i + 1}',
                            style: const pw.TextStyle(fontSize: 10.5),
                          ),
                        ),
                        pw.Expanded(
                          child: pw.Text(
                            q.lineItems[i].quantity > 1
                                ? '${q.lineItems[i].description} (Qty: ${q.lineItems[i].quantity.toStringAsFixed(0)})'
                                : q.lineItems[i].description,
                            style: const pw.TextStyle(fontSize: 10.5),
                          ),
                        ),
                        pw.SizedBox(
                          width: 110,
                          child: pw.Text(
                            AppFormatters.plainAmount(q.lineItems[i].amount),
                            textAlign: pw.TextAlign.right,
                            style: const pw.TextStyle(fontSize: 10.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (q.discount > 0)
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: pw.Row(
                      children: [
                        pw.SizedBox(width: 36),
                        pw.Expanded(
                          child: pw.Text(
                            'Discount',
                            style: const pw.TextStyle(fontSize: 10.5),
                          ),
                        ),
                        pw.SizedBox(
                          width: 110,
                          child: pw.Text(
                            '- ${AppFormatters.plainAmount(q.discount)}',
                            textAlign: pw.TextAlign.right,
                            style: const pw.TextStyle(fontSize: 10.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(
                      top: pw.BorderSide(color: rule, width: 0.8),
                    ),
                  ),
                  child: pw.Row(
                    children: [
                      pw.SizedBox(width: 36),
                      pw.Expanded(
                        child: pw.Text(
                          'Grand Total',
                          style: pw.TextStyle(
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                      pw.SizedBox(
                        width: 110,
                        child: pw.Text(
                          AppFormatters.plainAmount(q.total),
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(
                            fontSize: 10.5,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Amount in words: ${AppFormatters.amountInWords(q.total)}',
            style: pw.TextStyle(
              fontSize: 10,
              fontStyle: pw.FontStyle.italic,
              color: ink,
            ),
          ),
          pw.Text(
            'GST is not applicable. Techgajana Pvt. Ltd. is not registered under GST.',
            style: pw.TextStyle(
              fontSize: 10,
              fontStyle: pw.FontStyle.italic,
              color: ink,
            ),
          ),
          if (scopeLines.isNotEmpty) ...[
            sectionTitle('2. Scope of Work'),
            for (final line in scopeLines) bulletItem(line),
          ],
          if (paymentLines.isNotEmpty) ...[
            sectionTitle('${scopeLines.isNotEmpty ? 3 : 2}. Payment Terms'),
            for (final line in paymentLines) bulletItem(line),
          ],
          if (q.timeline.trim().isNotEmpty) ...[
            sectionTitle(
              '${(scopeLines.isNotEmpty ? 1 : 0) + (paymentLines.isNotEmpty ? 1 : 0) + 2}. Timeline',
            ),
            pw.Text(
              q.timeline.trim(),
              style: const pw.TextStyle(fontSize: 10.5, color: ink),
            ),
          ],
          if (termsLines.isNotEmpty) ...[
            sectionTitle(
              '${(scopeLines.isNotEmpty ? 1 : 0) + (paymentLines.isNotEmpty ? 1 : 0) + (q.timeline.trim().isNotEmpty ? 1 : 0) + 2}. Terms & Conditions',
            ),
            for (var i = 0; i < termsLines.length; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 14, bottom: 3),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '${i + 1}.  ',
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        termsLines[i],
                        style: const pw.TextStyle(fontSize: 10.5, color: ink),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );

    // Page 2: 6. Cancellation Policy + Bottom-aligned Signatory & Client Acceptance
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 42, vertical: 36),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (cancelLines.isNotEmpty) ...[
              pw.Text(
                '${(scopeLines.isNotEmpty ? 1 : 0) + (paymentLines.isNotEmpty ? 1 : 0) + (q.timeline.trim().isNotEmpty ? 1 : 0) + (termsLines.isNotEmpty ? 1 : 0) + 2}. Cancellation Policy',
                style: pw.TextStyle(
                  fontSize: 12.5,
                  fontWeight: pw.FontWeight.bold,
                  color: ink,
                ),
              ),
              pw.SizedBox(height: 8),
              for (final line in cancelLines) bulletItem(line),
            ],
            if (q.notes.trim().isNotEmpty) ...[
              pw.SizedBox(height: 12),
              pw.Text(
                'Additional Notes: ${q.notes.trim()}',
                style: const pw.TextStyle(fontSize: 10, color: muted),
              ),
            ],
            pw.SizedBox(height: 16),
            pw.Text(
              'We look forward to working with ${q.customerName}.',
              style: const pw.TextStyle(fontSize: 10.5, color: ink),
            ),
            pw.Spacer(),
            pw.Text(
              'Yours sincerely,',
              style: const pw.TextStyle(fontSize: 10.5),
            ),
            pw.SizedBox(height: 26),
            pw.Text(
              'Authorised Signatory',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: ink,
              ),
            ),
            pw.Text(
              'Techgajana Pvt. Ltd.',
              style: const pw.TextStyle(fontSize: 10.5, color: ink),
            ),
            pw.Text(
              'Murali Karthik • COO • 93600 64374',
              style: const pw.TextStyle(fontSize: 10.5, color: ink),
            ),
            pw.SizedBox(height: 24),
            pw.Text(
              'Client Acceptance:',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: ink,
              ),
            ),
            pw.SizedBox(height: 14),
            pw.Row(
              children: [
                pw.Expanded(
                  child: pw.Text(
                    'Name: _____________________',
                    style: const pw.TextStyle(fontSize: 10.5),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    'Signature: _____________________',
                    style: const pw.TextStyle(fontSize: 10.5),
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    'Date: _______________',
                    style: const pw.TextStyle(fontSize: 10.5),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> _buildDocument({
    required String docTitle,
    required String docNumber,
    required String partyHeading,
    required String statusLabel,
    required DateTime issueDate,
    required String secondaryDateLabel,
    required DateTime secondaryDate,
    required String customerName,
    required String customerEmail,
    required String customerPhone,
    required String customerAddress,
    required List<BillingLineItem> lineItems,
    required double subtotal,
    required double discount,
    required double total,
    required String notes,
  }) async {
    final doc = pw.Document();
    const indigo = PdfColor.fromInt(0xFF4F46E5);
    const slate = PdfColor.fromInt(0xFF0F172A);
    const muted = PdfColor.fromInt(0xFF475569);
    const border = PdfColor.fromInt(0xFFE2E8F0);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'TG NEXUS',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: indigo,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Enterprise Business Management',
                    style: const pw.TextStyle(fontSize: 10, color: muted),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    docTitle,
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: slate,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    docNumber,
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: indigo,
                    ),
                  ),
                  pw.Text(
                    'Status: $statusLabel',
                    style: const pw.TextStyle(fontSize: 10, color: muted),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Divider(color: border),
          pw.SizedBox(height: 14),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    partyHeading,
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: muted,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    customerName,
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: slate,
                    ),
                  ),
                  if (customerPhone.isNotEmpty)
                    pw.Text(customerPhone, style: const pw.TextStyle(fontSize: 10)),
                  if (customerEmail.isNotEmpty)
                    pw.Text(customerEmail, style: const pw.TextStyle(fontSize: 10)),
                  if (customerAddress.isNotEmpty)
                    pw.Text(
                      customerAddress,
                      style: const pw.TextStyle(fontSize: 10, color: muted),
                    ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Issue Date: ${AppFormatters.date(issueDate)}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '$secondaryDateLabel: ${AppFormatters.date(secondaryDate)}',
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 10,
              color: PdfColors.white,
            ),
            headerDecoration: const pw.BoxDecoration(color: indigo),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.all(8),
            headers: const ['#', 'Description', 'Qty', 'Rate', 'Amount'],
            data: [
              for (var i = 0; i < lineItems.length; i++)
                [
                  '${i + 1}',
                  lineItems[i].description,
                  lineItems[i].quantity.toStringAsFixed(0),
                  AppFormatters.currency(lineItems[i].rate),
                  AppFormatters.currency(lineItems[i].amount),
                ],
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.SizedBox(
              width: 220,
              child: pw.Column(
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('Subtotal', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text(AppFormatters.currency(subtotal)),
                    ],
                  ),
                  pw.SizedBox(height: 6),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('Discount', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('- ${AppFormatters.currency(discount)}'),
                    ],
                  ),
                  pw.Divider(color: border),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'Total',
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        AppFormatters.currency(total),
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: indigo,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (notes.isNotEmpty) ...[
            pw.SizedBox(height: 24),
            pw.Text(
              'Notes',
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: muted,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(notes, style: const pw.TextStyle(fontSize: 10, color: slate)),
          ],
          pw.SizedBox(height: 32),
          pw.Divider(color: border),
          pw.SizedBox(height: 8),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Thank you for your business!',
                style: const pw.TextStyle(fontSize: 9.5, color: muted),
              ),
              pw.Text(
                'Authorized Signatory — TG NEXUS',
                style: pw.TextStyle(
                  fontSize: 9.5,
                  fontWeight: pw.FontWeight.bold,
                  color: slate,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }
}
