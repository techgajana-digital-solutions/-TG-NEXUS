import 'dart:io';
import 'dart:typed_data';

Uint8List? readLocalFileBytesIfExists(List<String> paths) {
  for (final path in paths) {
    final file = File(path);
    if (file.existsSync()) {
      return file.readAsBytesSync();
    }
  }
  return null;
}

Future<void> sendQuotationOnWhatsAppPlatform({
  required Uint8List pdfBytes,
  required String safeName,
  required String phone,
}) async {
  final userProfile = Platform.environment['USERPROFILE'];
  Directory targetDir = Directory.systemTemp;
  if (userProfile != null && userProfile.isNotEmpty) {
    final downloadsDir = Directory('$userProfile\\Downloads');
    if (await downloadsDir.exists()) {
      targetDir = downloadsDir;
    }
  }
  final file = File('${targetDir.path}\\$safeName.pdf');
  await file.writeAsBytes(pdfBytes);
  final savedPath = file.path;

  final escapedPath = savedPath.replaceAll("'", "''");
  final waUrl = phone.isNotEmpty
      ? 'https://web.whatsapp.com/send?phone=$phone'
      : 'https://web.whatsapp.com/';

  await Future.wait([
    Process.run('powershell', [
      '-NoProfile',
      '-Command',
      "Set-Clipboard -Path '$escapedPath'",
    ]),
    Process.start(
      'cmd',
      ['/c', 'start', '', waUrl],
    ),
  ]);
}
