// Compact Crop panel — zoom slider only (inline, minimal height).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_panel_shell.dart';

/// Crop aspect choice for the Crop tool.
enum CropAspectOption {
  original,
  free,
  ratio11,
  ratio45,
  ratio916,
  ratio169,
  ratio34,
  ratio43,
}

extension CropAspectOptionX on CropAspectOption {
  String get label {
    switch (this) {
      case CropAspectOption.original:
        return 'Original';
      case CropAspectOption.free:
        return 'Free';
      case CropAspectOption.ratio11:
        return '1:1';
      case CropAspectOption.ratio45:
        return '4:5';
      case CropAspectOption.ratio916:
        return '9:16';
      case CropAspectOption.ratio169:
        return '16:9';
      case CropAspectOption.ratio34:
        return '3:4';
      case CropAspectOption.ratio43:
        return '4:3';
    }
  }

  /// Null = keep source / freeform visual (no forced frame).
  double? get aspectRatio {
    switch (this) {
      case CropAspectOption.original:
      case CropAspectOption.free:
        return null;
      case CropAspectOption.ratio11:
        return 1;
      case CropAspectOption.ratio45:
        return 4 / 5;
      case CropAspectOption.ratio916:
        return 9 / 16;
      case CropAspectOption.ratio169:
        return 16 / 9;
      case CropAspectOption.ratio34:
        return 3 / 4;
      case CropAspectOption.ratio43:
        return 4 / 3;
    }
  }
}

/// Live crop draft while the Crop tool is open.
class CropDraft {
  const CropDraft({
    this.aspect = CropAspectOption.original,
    this.zoom = 0,
    this.offsetX = 0,
    this.offsetY = 0,
  });

  final CropAspectOption aspect;
  final int zoom;
  final double offsetX;
  final double offsetY;

  double get previewZoom => 1.0 + (zoom / 50.0) * 0.45;

  CropDraft copyWith({
    CropAspectOption? aspect,
    int? zoom,
    double? offsetX,
    double? offsetY,
  }) {
    return CropDraft(
      aspect: aspect ?? this.aspect,
      zoom: (zoom ?? this.zoom).clamp(-50, 50),
      offsetX: (offsetX ?? this.offsetX).clamp(-1.0, 1.0),
      offsetY: (offsetY ?? this.offsetY).clamp(-1.0, 1.0),
    );
  }
}

/// Short inline Crop chrome.
class EditorCropPanel extends StatelessWidget {
  const EditorCropPanel({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.onConfirm,
  });

  final CropDraft draft;
  final ValueChanged<CropDraft> onChanged;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: 'Crop',
      onConfirm: onConfirm,
      height: 108,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 12, 10),
        child: Row(
          children: [
            Icon(
              Icons.zoom_in_rounded,
              color: home.actionLabelColor,
              size: 20,
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: home.actionPhotoColor,
                  inactiveTrackColor:
                      home.actionPhotoColor.withValues(alpha: 0.22),
                  thumbColor: home.actionPhotoColor,
                  overlayColor:
                      home.actionPhotoColor.withValues(alpha: 0.16),
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 8,
                  ),
                ),
                child: Slider(
                  value: draft.zoom.toDouble(),
                  min: -50,
                  max: 50,
                  divisions: 100,
                  onChanged: (v) => onChanged(draft.copyWith(zoom: v.round())),
                ),
              ),
            ),
            Text(
              '${draft.zoom > 0 ? '+' : ''}${draft.zoom}',
              style: TextStyle(
                color: home.brandTextColor,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
