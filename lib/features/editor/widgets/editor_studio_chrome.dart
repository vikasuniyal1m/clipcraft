// Neutral dark studio chrome tokens and shared empty-state preview for the editor.

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/custom_button.dart';

/// Neutral dark studio workspace background so preview colors stay accurate.
const Color kEditorStudioBackground = Color(0xFF0D0D0F);

/// Elevated studio surface for top bar, bottom dock, and safe-area skirt.
const Color kEditorStudioSurface = Color(0xFF16161A);

/// Subtle hairline border separating studio surfaces.
const Color kEditorStudioDivider = Color(0xFF26262E);

/// Primary light foreground on dark studio chrome.
const Color kEditorStudioOnSurface = Color(0xFFF5F5F7);

/// Muted secondary foreground on dark studio chrome.
const Color kEditorStudioMuted = Color(0xFFA1A1AA);

/// Empty preview placeholder inviting the user to import clips.
class EditorEmptyPreview extends StatelessWidget {
  const EditorEmptyPreview({super.key, required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.defaultPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.video_library_outlined,
              size: 48,
              color: kEditorStudioMuted,
            ),
            const SizedBox(height: 12),
            const Text(
              'Add media to start editing',
              style: TextStyle(
                color: kEditorStudioOnSurface,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 180,
              child: CustomButton(
                label: 'Import videos',
                onPressed: onImport,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
