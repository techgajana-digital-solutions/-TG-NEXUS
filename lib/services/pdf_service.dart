import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:tg_nexus/core/utils/formatters.dart';
import 'package:tg_nexus/models/bdm_models.dart';
import 'package:tg_nexus/utils/platform_actions.dart';

class PdfService {
  PdfService._();

  static Future<Uint8List> buildInvoicePdfBytes(InvoiceRecord invoice) =>
      _buildTechgajanaInvoice(invoice);

  static Future<void> previewInvoice(InvoiceRecord invoice) async {
    final bytes = await _buildTechgajanaInvoice(invoice);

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
      final bytes = readLocalFileBytesIfExists(const [
        'assets/images/tg logo.jpeg',
        'public/tg-logo.png',
      ]);
      if (bytes != null) {
        return pw.Image(
          pw.MemoryImage(bytes),
          width: 48,
          height: 48,
          fit: pw.BoxFit.cover,
        );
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
        ? 'QUOTATION - ${q.projectTitle.trim().toUpperCase()}'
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
              pw.Container(
                width: 4,
                height: 4,
                margin: const pw.EdgeInsets.only(top: 4.5, right: 7),
                decoration: const pw.BoxDecoration(
                  color: ink,
                  shape: pw.BoxShape.circle,
                ),
              ),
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

    pw.Widget buildSignatoryFooter() => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.SizedBox(height: 12),
            pw.Text(
              'Yours sincerely,',
              style: const pw.TextStyle(fontSize: 10.5),
            ),
            pw.SizedBox(height: 22),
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
              'Murali Karthik | COO | 93600 64374',
              style: const pw.TextStyle(fontSize: 10.5, color: ink),
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              'Client Acceptance:',
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: ink,
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Row(
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    'Name: ______________',
                    maxLines: 1,
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ),
                pw.Expanded(
                  flex: 4,
                  child: pw.Text(
                    'Signature: ______________',
                    maxLines: 1,
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ),
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    'Date: ____________',
                    maxLines: 1,
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ),
              ],
            ),
          ],
        );

    pw.Document createDocWithFooterOnPage(
      int? targetPage, {
      bool includeSpaceProbe = false,
    }) {
      final d = pw.Document();
      d.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(horizontal: 42, vertical: 36),
          footer: targetPage == null
              ? null
              : (context) => context.pageNumber == targetPage
                  ? buildSignatoryFooter()
                  : pw.SizedBox.shrink(),
          build: (context) {
            var secNum = 1;
            String nextSec(String title) {
              secNum++;
              return '$secNum. $title';
            }

            return [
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
                        'Thiruvalluvar Street, Near MGR Statue, Villianur, Puducherry - 605110',
                        style: const pw.TextStyle(fontSize: 9.5, color: muted),
                      ),
                      pw.Text(
                        'Email: techgajana@gmail.com | Phone: +91 63826 19604',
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
          for (final key in q.resolvedSectionOrder) ...[
            if (key.startsWith('custom:')) ...[
              for (var i = 0; i < q.customSections.length; i++)
                if (key ==
                    'custom:${q.customSections[i].id.isNotEmpty ? q.customSections[i].id : i}')
                  if (q.customSections[i].heading.trim().isNotEmpty ||
                      q.customSections[i].rows.isNotEmpty) ...[
                    sectionTitle(
                      nextSec(
                        q.customSections[i].heading.trim().isNotEmpty
                            ? q.customSections[i].heading.trim()
                            : 'Details',
                      ),
                    ),
                    if (q.customSections[i].description.trim().isNotEmpty) ...[
                      pw.Text(
                        q.customSections[i].description.trim(),
                        style: const pw.TextStyle(fontSize: 10.5, color: ink),
                      ),
                      pw.SizedBox(height: 8),
                    ],
                    if (q.customSections[i].columns.isNotEmpty)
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
                                  bottom:
                                      pw.BorderSide(color: ink, width: 0.8),
                                ),
                              ),
                              child: pw.Row(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  for (final col
                                      in q.customSections[i].columns)
                                    pw.Expanded(
                                      child: pw.Padding(
                                        padding:
                                            const pw.EdgeInsets.only(right: 8),
                                        child: pw.Text(
                                          col,
                                          style: pw.TextStyle(
                                            fontSize: 10,
                                            fontWeight: pw.FontWeight.bold,
                                            color: ink,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            for (final row in q.customSections[i].rows)
                              pw.Padding(
                                padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 5,
                                ),
                                child: pw.Row(
                                  crossAxisAlignment:
                                      pw.CrossAxisAlignment.start,
                                  children: [
                                    for (var c = 0;
                                        c < q.customSections[i].columns.length;
                                        c++)
                                      pw.Expanded(
                                        child: pw.Padding(
                                          padding: const pw.EdgeInsets.only(
                                            right: 8,
                                          ),
                                          child: pw.Text(
                                            c < row.length ? row[c] : '',
                                            style: const pw.TextStyle(
                                              fontSize: 10,
                                              color: ink,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
            ] else if (key == 'scope' &&
                (q.scopeSections.isNotEmpty || scopeLines.isNotEmpty)) ...[
              if (q.scopeSections.isNotEmpty) ...[
                for (var sIdx = 0; sIdx < q.scopeSections.length; sIdx++)
                  pw.Padding(
                    padding: pw.EdgeInsets.zero,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        if (sIdx == 0) sectionTitle(nextSec('Scope of Work')),
                        if (q.scopeSections[sIdx].heading.trim().isNotEmpty)
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
                            child: pw.Text(
                              q.scopeSections[sIdx].heading.trim(),
                              style: pw.TextStyle(
                                fontSize: 11,
                                fontWeight: pw.FontWeight.bold,
                                color: ink,
                              ),
                            ),
                          ),
                        for (final pt in q.scopeSections[sIdx].points)
                          bulletItem(pt),
                      ],
                    ),
                  ),
              ] else
                pw.Padding(
                  padding: pw.EdgeInsets.zero,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      sectionTitle(nextSec('Scope of Work')),
                      for (final line in scopeLines) bulletItem(line),
                    ],
                  ),
                ),
            ] else if (key == 'payment' && paymentLines.isNotEmpty) ...[
              pw.Padding(
                padding: pw.EdgeInsets.zero,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    sectionTitle(nextSec('Payment Terms')),
                    for (final line in paymentLines) bulletItem(line),
                  ],
                ),
              ),
            ] else if (key == 'timeline' && q.timeline.trim().isNotEmpty) ...[
              pw.Padding(
                padding: pw.EdgeInsets.zero,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    sectionTitle(nextSec('Timeline')),
                    pw.Text(
                      q.timeline.trim(),
                      style: const pw.TextStyle(fontSize: 10.5, color: ink),
                    ),
                  ],
                ),
              ),
            ] else if (key == 'terms' && termsLines.isNotEmpty) ...[
              pw.Padding(
                padding: pw.EdgeInsets.zero,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    sectionTitle(nextSec('Terms & Conditions')),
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
                                style: const pw.TextStyle(
                                  fontSize: 10.5,
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ] else if (key == 'cancellation' && cancelLines.isNotEmpty) ...[
              pw.Padding(
                padding: pw.EdgeInsets.zero,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    sectionTitle(nextSec('Cancellation Policy')),
                    for (final line in cancelLines) bulletItem(line),
                  ],
                ),
              ),
            ],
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
          if (includeSpaceProbe) pw.SizedBox(height: 165),
        ];
          },
        ),
      );
      return d;
    }

    final bodyDoc = createDocWithFooterOnPage(null);
    await bodyDoc.save();
    final bodyPages = bodyDoc.document.pdfPageList.pages.length;

    final probeDoc = createDocWithFooterOnPage(null, includeSpaceProbe: true);
    await probeDoc.save();
    final probePages = probeDoc.document.pdfPageList.pages.length;

    if (probePages == bodyPages) {
      final finalDoc = createDocWithFooterOnPage(bodyPages);
      return finalDoc.save();
    }

    final finalDoc = createDocWithFooterOnPage(null);
    finalDoc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 42, vertical: 36),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Spacer(),
            buildSignatoryFooter(),
          ],
        ),
      ),
    );
    return finalDoc.save();
  }

  static Future<Uint8List> _buildTechgajanaInvoice(InvoiceRecord inv) async {
    final doc = pw.Document();
    final logoWidget = await _loadTgLogoWidget();
    const ink = PdfColor.fromInt(0xFF0F172A);
    const muted = PdfColor.fromInt(0xFF64748B);
    const gold = PdfColor.fromInt(0xFFB48436);
    const goldDark = PdfColor.fromInt(0xFF926829);
    const cardBg = PdfColor.fromInt(0xFFFDFBF7);
    const warmHighlight = PdfColor.fromInt(0xFFF7EFE2);
    const tableHeaderBg = PdfColor.fromInt(0xFFF8FAFC);
    const border = PdfColor.fromInt(0xFFE2E8F0);
    const warmBorder = PdfColor.fromInt(0xFFEADFC9);

    String fmtAmt(double v) => 'Rs. ${AppFormatters.plainAmount(v)}';

    final statusColor = switch (inv.status) {
      InvoiceStatus.paid => const PdfColor.fromInt(0xFF059669),
      InvoiceStatus.overdue => const PdfColor.fromInt(0xFFDC2626),
      InvoiceStatus.sent => const PdfColor.fromInt(0xFF2563EB),
      InvoiceStatus.draft => muted,
    };

    pw.Widget goldAccentHeader(String title) => pw.Row(
          children: [
            pw.Container(
              width: 3,
              height: 12,
              decoration: pw.BoxDecoration(
                color: gold,
                borderRadius: pw.BorderRadius.circular(1.5),
              ),
            ),
            pw.SizedBox(width: 7),
            pw.Text(
              title,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 0.7,
                color: const PdfColor.fromInt(0xFF334155),
              ),
            ),
          ],
        );

    final billToName = inv.customerPhone.trim().isNotEmpty
        ? '${inv.customerName} ( ${inv.customerPhone.trim()} )'
        : inv.customerName;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 38, vertical: 34),
        build: (context) => [
          // Header: Logo + Company Details + INVOICE #
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              logoWidget,
              pw.SizedBox(width: 14),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'TechGajana Private Limited',
                      style: pw.TextStyle(
                        fontSize: 13.5,
                        fontWeight: pw.FontWeight.bold,
                        color: ink,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      'Thiruvalluvar street, Near MGR statue, Villianur, Puducherry - 605110',
                      style: const pw.TextStyle(fontSize: 8.5, color: muted),
                    ),
                    pw.SizedBox(height: 1.5),
                    pw.Text(
                      'CIN: U62099PY2026PT009675',
                      style: const pw.TextStyle(fontSize: 8.5, color: muted),
                    ),
                    pw.SizedBox(height: 1.5),
                    pw.Text(
                      'Contact : 9486361101',
                      style: const pw.TextStyle(fontSize: 8.5, color: muted),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'INVOICE',
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.0,
                      color: const PdfColor.fromInt(0xFF1E293B),
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    '#${inv.invoiceNumber}',
                    style: const pw.TextStyle(fontSize: 9, color: muted),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Divider(color: border, thickness: 0.8),
          pw.SizedBox(height: 12),
          // Invoice Date & Payment Status Card
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFFFAFAFA),
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: border, width: 0.8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'INVOICE DATE',
                      style: const pw.TextStyle(
                        fontSize: 7.5,
                        letterSpacing: 0.6,
                        color: muted,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      AppFormatters.date(inv.issueDate),
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: ink,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'PAYMENT STATUS',
                      style: const pw.TextStyle(
                        fontSize: 7.5,
                        letterSpacing: 0.6,
                        color: muted,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      inv.status.label,
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          // BILL TO
          goldAccentHeader('BILL TO'),
          pw.SizedBox(height: 6),
          pw.Text(
            billToName,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
          if (inv.customerEmail.trim().isNotEmpty) ...[
            pw.SizedBox(height: 2),
            pw.Text(
              inv.customerEmail.trim(),
              style: const pw.TextStyle(fontSize: 8.5, color: muted),
            ),
          ],
          if (inv.customerAddress.trim().isNotEmpty) ...[
            pw.SizedBox(height: 2),
            pw.Text(
              inv.customerAddress.trim(),
              style: const pw.TextStyle(fontSize: 8.5, color: muted),
            ),
          ],
          pw.SizedBox(height: 14),
          // Line Items Table
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: const pw.BoxDecoration(
              color: tableHeaderBg,
              border: pw.Border(
                top: pw.BorderSide(color: border, width: 0.8),
                bottom: pw.BorderSide(color: border, width: 0.8),
              ),
            ),
            child: pw.Row(
              children: [
                pw.SizedBox(
                  width: 28,
                  child: pw.Text(
                    '#',
                    style: const pw.TextStyle(fontSize: 8, color: muted),
                  ),
                ),
                pw.Expanded(
                  flex: 5,
                  child: pw.Text(
                    'DESCRIPTION',
                    style: const pw.TextStyle(fontSize: 8, color: muted),
                  ),
                ),
                pw.SizedBox(
                  width: 68,
                  child: pw.Text(
                    'QTY',
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(fontSize: 8, color: muted),
                  ),
                ),
                pw.SizedBox(
                  width: 78,
                  child: pw.Text(
                    'RATE',
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(fontSize: 8, color: muted),
                  ),
                ),
                pw.SizedBox(
                  width: 44,
                  child: pw.Text(
                    'GST',
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(fontSize: 8, color: muted),
                  ),
                ),
                pw.SizedBox(
                  width: 82,
                  child: pw.Text(
                    'AMOUNT',
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(fontSize: 8, color: muted),
                  ),
                ),
              ],
            ),
          ),
          for (var i = 0; i < inv.lineItems.length; i++)
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              decoration: const pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: border, width: 0.6),
                ),
              ),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 28,
                    child: pw.Text(
                      (i + 1).toString().padLeft(2, '0'),
                      style: const pw.TextStyle(fontSize: 9, color: muted),
                    ),
                  ),
                  pw.Expanded(
                    flex: 5,
                    child: pw.Text(
                      inv.lineItems[i].description,
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: ink,
                      ),
                    ),
                  ),
                  pw.SizedBox(
                    width: 68,
                    child: pw.Text(
                      inv.lineItems[i].formattedQty,
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 8.5, color: muted),
                    ),
                  ),
                  pw.SizedBox(
                    width: 78,
                    child: pw.Text(
                      fmtAmt(inv.lineItems[i].rate),
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(fontSize: 9, color: ink),
                    ),
                  ),
                  pw.SizedBox(
                    width: 44,
                    child: pw.Text(
                      '-',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 9, color: muted),
                    ),
                  ),
                  pw.SizedBox(
                    width: 82,
                    child: pw.Text(
                      fmtAmt(inv.lineItems[i].amount),
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        fontSize: 9.5,
                        fontWeight: pw.FontWeight.bold,
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          pw.SizedBox(height: 16),
          // Payment Summary (Left) + Totals (Right)
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 5,
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    color: cardBg,
                    borderRadius: pw.BorderRadius.circular(6),
                    border: pw.Border.all(color: warmBorder, width: 0.8),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Center(child: goldAccentHeader('PAYMENT SUMMARY')),
                      pw.SizedBox(height: 10),
                      if (inv.payments.isEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(bottom: 8),
                          child: pw.Text(
                            'No payments recorded yet.',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: muted,
                            ),
                          ),
                        )
                      else
                        for (final p in inv.payments) ...[
                          pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text(
                                p.label,
                                style: const pw.TextStyle(
                                  fontSize: 9.5,
                                  color: ink,
                                ),
                              ),
                              pw.Text(
                                fmtAmt(p.amount),
                                style: pw.TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: pw.FontWeight.bold,
                                  color: ink,
                                ),
                              ),
                            ],
                          ),
                          pw.SizedBox(height: 1.5),
                          pw.Text(
                            AppFormatters.date(p.date),
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: muted,
                            ),
                          ),
                          pw.SizedBox(height: 8),
                        ],
                      pw.Divider(color: warmBorder, thickness: 0.6),
                      pw.SizedBox(height: 4),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'Total received',
                            style: const pw.TextStyle(
                              fontSize: 9,
                              color: ink,
                            ),
                          ),
                          pw.Text(
                            fmtAmt(inv.totalReceived),
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: ink,
                            ),
                          ),
                        ],
                      ),
                      pw.SizedBox(height: 8),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: pw.BoxDecoration(
                          color: warmHighlight,
                          borderRadius: pw.BorderRadius.circular(4),
                        ),
                        child: pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                          children: [
                            pw.Text(
                              'Remaining balance',
                              style: pw.TextStyle(
                                fontSize: 9,
                                fontWeight: pw.FontWeight.bold,
                                color: goldDark,
                              ),
                            ),
                            pw.Text(
                              fmtAmt(inv.remainingBalance),
                              style: pw.TextStyle(
                                fontSize: 10.5,
                                fontWeight: pw.FontWeight.bold,
                                color: goldDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.SizedBox(width: 24),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'Line total',
                          style: const pw.TextStyle(fontSize: 9, color: muted),
                        ),
                        pw.Text(
                          fmtAmt(inv.subtotal),
                          style: const pw.TextStyle(fontSize: 9, color: ink),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 6),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'Subtotal',
                          style: const pw.TextStyle(fontSize: 9, color: muted),
                        ),
                        pw.Text(
                          fmtAmt(inv.subtotal),
                          style: const pw.TextStyle(fontSize: 9, color: ink),
                        ),
                      ],
                    ),
                    if (inv.discount > 0) ...[
                      pw.SizedBox(height: 6),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'Discount',
                            style: const pw.TextStyle(
                              fontSize: 9,
                              color: muted,
                            ),
                          ),
                          pw.Text(
                            '- ${fmtAmt(inv.discount)}',
                            style: const pw.TextStyle(
                              fontSize: 9,
                              color: PdfColor.fromInt(0xFFDC2626),
                            ),
                          ),
                        ],
                      ),
                    ],
                    pw.SizedBox(height: 10),
                    pw.Divider(color: border, thickness: 0.8),
                    pw.SizedBox(height: 10),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'INVOICE TOTAL',
                          style: pw.TextStyle(
                            fontSize: 9.5,
                            fontWeight: pw.FontWeight.bold,
                            color: ink,
                          ),
                        ),
                        pw.Text(
                          fmtAmt(inv.total),
                          style: pw.TextStyle(
                            fontSize: 13.5,
                            fontWeight: pw.FontWeight.bold,
                            color: ink,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 20),
          pw.Divider(color: border, thickness: 0.8),
          pw.SizedBox(height: 12),
          // TERMS & CONDITIONS (Two columns)
          goldAccentHeader('TERMS  & CONDITIONS'),
          pw.SizedBox(height: 8),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    for (final t in const [
                      'Payment shall be made according to the payment schedule mentioned in this invoice.',
                      'The remaining balance is payable as agreed in the project payment schedule.',
                      'Project delivery timelines depend on the timely receipt of required content, approvals, and payments from the client.',
                      'All payments should be made to the official payment details provided by TechGajana Private Limited.',
                    ]) ...[
                      pw.Text(
                        t,
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: muted,
                          lineSpacing: 1.5,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(width: 24),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    for (final t in const [
                      'Any advance payment received will be adjusted against the total invoice amount.',
                      'Any additional features, modifications, or services beyond the agreed scope will be charged separately.',
                      'Any applicable taxes will be charged as specified in the invoice.',
                    ]) ...[
                      pw.Text(
                        t,
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: muted,
                          lineSpacing: 1.5,
                        ),
                      ),
                      pw.SizedBox(height: 6),
                    ],
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Divider(color: border, thickness: 0.8),
          pw.SizedBox(height: 22),
          // Authorized Signatory (right) + Thank You (bottom center)
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.SizedBox(height: 28),
                pw.Text(
                  'Authorized signatory',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: ink,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'For TechGajana Private Limited',
                  style: const pw.TextStyle(fontSize: 8, color: muted),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Center(
            child: pw.Column(
              children: [
                pw.Text(
                  'THANK YOU FOR YOUR BUSINESS',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    letterSpacing: 0.8,
                    color: goldDark,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  'We appreciate the opportunity to work with you.',
                  style: const pw.TextStyle(fontSize: 8.5, color: muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return doc.save();
  }
}
