// Lightweight C2PA-adjacent provenance sidecar (full C2PA later).

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Writes a JSON provenance sidecar next to [videoPath].
///
/// Not a signed C2PA manifest yet — stores claim metadata so a future
/// `c2patool` pass can embed it. Returns the sidecar path, or null when off.
Future<String?> writeC2paSidecar({
  required String videoPath,
  required bool enabled,
  String claimGenerator = 'ClipCraft',
  String? brandName,
}) async {
  if (!enabled) return null;
  final file = File(videoPath);
  if (!file.existsSync()) return null;
  final sidecar = p.setExtension(videoPath, '.c2pa.json');
  final payload = {
    'claim_generator': claimGenerator,
    'title': brandName?.trim().isNotEmpty == true ? brandName!.trim() : 'Export',
    'created': DateTime.now().toUtc().toIso8601String(),
    'format': 'video/mp4',
    'instance_id': 'xmp:iid:${DateTime.now().microsecondsSinceEpoch}',
    'assertions': [
      {
        'label': 'c2pa.actions',
        'data': {
          'actions': [
            {'action': 'c2pa.created', 'softwareAgent': claimGenerator},
          ],
        },
      },
    ],
  };
  await File(sidecar).writeAsString(
    const JsonEncoder.withIndent('  ').convert(payload),
    flush: true,
  );
  return sidecar;
}
