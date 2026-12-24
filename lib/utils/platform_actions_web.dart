import 'dart:js_interop';
import 'dart:typed_data';

import 'package:printing/printing.dart';

@JS('window.open')
external void _windowOpen(String url, String target);

Uint8List? readLocalFileBytesIfExists(List<String> paths) => null;

Future<void> sendQuotationOnWhatsAppPlatform({
  required Uint8List pdfBytes,
  required String safeName,
  required String phone,
}) async {
  final waUrl = phone.isNotEmpty
      ? 'https://web.whatsapp.com/send?phone=$phone'
      : 'https://web.whatsapp.com/';
  _windowOpen(waUrl, '_blank');
  await Printing.sharePdf(bytes: pdfBytes, filename: '$safeName.pdf');
}
