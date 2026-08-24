// Bottom sheet to create a new editor project.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../models/canvas_preset.dart';
import '../models/editor_project.dart';
import '../providers/project_action_provider.dart';

/// Presents name + canvas preset and returns the created [EditorProject].
class CreateProjectSheet extends ConsumerStatefulWidget {
  /// Creates the sheet content.
  const CreateProjectSheet({super.key});

  @override
  ConsumerState<CreateProjectSheet> createState() => _CreateProjectSheetState();
}

class _CreateProjectSheetState extends ConsumerState<CreateProjectSheet> {
  final _nameController = TextEditingController(text: 'Untitled');
  CanvasPreset _preset = CanvasPreset.portrait916;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final project = await ref.read(projectActionProvider.notifier).createProject(
          name: _nameController.text,
          canvasPreset: _preset,
        );
    if (!mounted) return;
    if (project != null) {
      Navigator.of(context).pop(project);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final action = ref.watch(projectActionProvider);
    final actionError = action.hasError
        ? (action.error is FailureException
            ? (action.error! as FailureException).message
            : action.error.toString())
        : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('New video project', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppConstants.compactPadding),
        CustomTextField(
          label: 'Project name',
          controller: _nameController,
          textInputAction: TextInputAction.done,
          enabled: !action.isLoading,
        ),
        const SizedBox(height: AppConstants.compactPadding),
        Text('Canvas', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<CanvasPreset>(
          segments: CanvasPresetX.createChoices
              .map(
                (preset) => ButtonSegment<CanvasPreset>(
                  value: preset,
                  label: Text(preset.label),
                ),
              )
              .toList(),
          selected: {_preset},
          onSelectionChanged: action.isLoading
              ? null
              : (selection) {
                  setState(() => _preset = selection.first);
                },
        ),
        if (actionError != null) ...[
          const SizedBox(height: AppConstants.compactPadding),
          Text(
            actionError,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: AppConstants.defaultPadding),
        CustomButton(
          label: 'Create',
          isLoading: action.isLoading,
          onPressed: _submit,
        ),
      ],
    );
  }
}
