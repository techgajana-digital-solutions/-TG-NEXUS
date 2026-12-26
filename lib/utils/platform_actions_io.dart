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

Future<Directory> _resolveDownloadsDir() async {
  final userProfile = Platform.environment['USERPROFILE'];
  // 1. Check Windows Shell Folders registry for redirected/OneDrive Downloads
  try {
    final res = await Process.run('reg', [
      'query',
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders',
      '/v',
      '{374DE290-123F-4565-9164-39C4925E46B7}',
    ]);
    if (res.exitCode == 0) {
      final out = res.stdout.toString();
      final match =
          RegExp(r'REG_(?:EXPAND_)?SZ\s+(.+)$', multiLine: true).firstMatch(out);
      if (match != null) {
        var path = match.group(1)!.trim();
        if (userProfile != null && userProfile.isNotEmpty) {
          path = path.replaceAll('%USERPROFILE%', userProfile);
        }
        final dir = Directory(path);
        if (await dir.exists()) return dir;
      }
    }
  } catch (_) {}

  if (userProfile != null && userProfile.isNotEmpty) {
    for (final candidate in [
      '$userProfile\\Downloads',
      '$userProfile\\OneDrive\\Downloads',
    ]) {
      final dir = Directory(candidate);
      if (await dir.exists()) return dir;
    }
  }
  return Directory.systemTemp;
}

Future<String> downloadPdfPlatform({
  required Uint8List pdfBytes,
  required String safeName,
}) async {
  final targetDir = await _resolveDownloadsDir();
  final file = File('${targetDir.path}\\$safeName.pdf');
  await file.writeAsBytes(pdfBytes, flush: true);
  return file.path;
}

Future<String> sendQuotationOnWhatsAppPlatform({
  required Uint8List pdfBytes,
  required String safeName,
  required String phone,
}) async {
  final savedPath = await downloadPdfPlatform(
    pdfBytes: pdfBytes,
    safeName: safeName,
  );

  final escapedPath = savedPath.replaceAll("'", "''");
  final waUrl = phone.isNotEmpty
      ? 'https://web.whatsapp.com/send?phone=$phone'
      : 'https://web.whatsapp.com/';

  await Future.wait([
    Process.run('powershell', [
      '-NoProfile',
      '-STA',
      '-Command',
      "Set-Clipboard -Path '$escapedPath'",
    ]),
    Process.start(
      'cmd',
      ['/c', 'start', '', waUrl],
    ),
  ]);
  return savedPath;
}

Future<void> openUrlPlatform(String url) async {
  final normalized =
      url.startsWith('http://') || url.startsWith('https://')
          ? url
          : 'https://$url';
  await Process.start('cmd', ['/c', 'start', '', normalized]);
}
