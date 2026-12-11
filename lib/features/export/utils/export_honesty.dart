// Pre-export checks — surfaces preview-only FX and other WYSIWYG gaps.

import 'dart:io';

import '../../projects/models/editor_project.dart';
import '../../projects/models/preview_look.dart';
import 'pve_render_mapper.dart';
import 'visual_effect_export_mapper.dart';

/// True when any clip has a real on-disk `.cube` LUT attached.
bool projectHasCubeLut(EditorProject project) {
  for (final clip in project.videoClips) {
    final path = clip.filter.lutPath?.trim();
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return true;
    }
  }
  return false;
}

/// Severity for export honesty messages.
enum ExportWarningSeverity {
  /// Informational — export proceeds.
  info,

  /// User should know — export proceeds with confirmation.
  warning,

  /// Export must not proceed until resolved.
  blocking,
}

/// One export honesty issue.
class ExportWarning {
  const ExportWarning({
    required this.message,
    this.severity = ExportWarningSeverity.warning,
  });

  final String message;
  final ExportWarningSeverity severity;
}

/// Returns human-readable warnings for [project] before export.
List<ExportWarning> analyzeExportHonesty(EditorProject project) {
  final warnings = <ExportWarning>[];
  final effectId = project.look.visualEffect;

  if (isPreviewOnlyVisualEffect(effectId)) {
    final label = visualEffectCatalog
            .where((e) => e.id == effectId)
            .map((e) => e.label)
            .firstOrNull ??
        effectId!;
    warnings.add(
      ExportWarning(
        message:
            'Effect "$label" is preview-only and will not appear in your export. '
            'Remove it or pick Blur/Frost before exporting.',
        severity: ExportWarningSeverity.blocking,
      ),
    );
  }

  final gifCount = project.stickerLayers.where((l) => l.isGif).length;
  if (gifCount > 0) {
    warnings.add(
      ExportWarning(
        message: gifCount == 1
            ? '1 animated GIF sticker will be baked into the export.'
            : '$gifCount animated GIF stickers will be baked into the export.',
        severity: ExportWarningSeverity.info,
      ),
    );
  }

  if (projectHasCubeLut(project) && isPveExportSupported()) {
    warnings.add(
      const ExportWarning(
        message:
            'A .cube LUT is attached — export will use the FFmpeg engine so '
            'the LUT is baked into the MP4 (live preview still shows grade only).',
        severity: ExportWarningSeverity.info,
      ),
    );
  }

  for (final clip in project.videoClips) {
    final path = clip.filter.lutPath?.trim();
    if (path == null || path.isEmpty) continue;
    if (!File(path).existsSync()) {
      warnings.add(
        ExportWarning(
          message:
              'LUT file missing for a clip ($path). Export will skip that '
              'grade until you re-import the .cube.',
          severity: ExportWarningSeverity.warning,
        ),
      );
      break;
    }
  }

  // Lottie overlays are baked into a real animated GIF file right before
  // export (see ExportActionNotifier.exportProject), so — unlike the gif
  // count above — there's nothing to warn about here.

  return warnings;
}

/// True when export must be blocked until the user fixes preview-only FX.
bool exportBlockedByHonesty(EditorProject project) {
  return analyzeExportHonesty(project)
      .any((w) => w.severity == ExportWarningSeverity.blocking);
}
