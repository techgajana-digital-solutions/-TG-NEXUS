import 'dart:js_interop';
import 'dart:typed_data';

import 'package:printing/printing.dart';

@JS('window.open')
external void _windowOpen(String url, String target);

Uint8List? readLocalFileBytesIfExists(List<String> paths) => null;

Future<String> downloadPdfPlatform({
  required Uint8List pdfBytes,
  required String safeName,
}) async {
  await Printing.sharePdf(bytes: pdfBytes, filename: '$safeName.pdf');
  return '$safeName.pdf';
}

Future<String> sendQuotationOnWhatsAppPlatform({
  required Uint8List pdfBytes,
  required String safeName,
  required String phone,
}) async {
  final waUrl = phone.isNotEmpty
      ? 'https://web.whatsapp.com/send?phone=$phone'
      : 'https://web.whatsapp.com/';
  _windowOpen(waUrl, '_blank');
  await Printing.sharePdf(bytes: pdfBytes, filename: '$safeName.pdf');
  return '$safeName.pdf';
}

Future<void> openUrlPlatform(String url) async {
  final normalized =
      url.startsWith('http://') || url.startsWith('https://')
          ? url
          : 'https://$url';
  _windowOpen(normalized, '_blank');
}
