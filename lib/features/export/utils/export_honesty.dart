// Pre-export checks — surfaces preview-only FX and other WYSIWYG gaps.

import '../../projects/models/editor_project.dart';
import '../../projects/models/preview_look.dart';
import 'visual_effect_export_mapper.dart';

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

  // Lottie overlays have no on-disk video/image file to hand ffmpeg — the
  // overlay pipeline silently skips any sticker layer with no sourcePath
  // (see _buildStickerOverlays), so tell the user up front instead of
  // letting the sticker just not show up in the exported video.
  final lottieCount = project.stickerLayers.where((l) => l.isLottie).length;
  if (lottieCount > 0) {
    warnings.add(
      ExportWarning(
        message: lottieCount == 1
            ? '1 animated sticker is editor-preview-only and will not appear in the export.'
            : '$lottieCount animated stickers are editor-preview-only and will not appear in the export.',
        severity: ExportWarningSeverity.warning,
      ),
    );
  }

  return warnings;
}

/// True when export must be blocked until the user fixes preview-only FX.
bool exportBlockedByHonesty(EditorProject project) {
  return analyzeExportHonesty(project)
      .any((w) => w.severity == ExportWarningSeverity.blocking);
}
