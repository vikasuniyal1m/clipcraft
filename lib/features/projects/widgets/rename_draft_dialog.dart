// Rename draft dialog — owns [TextEditingController] lifecycle.

import 'package:flutter/material.dart';

import '../../../core/widgets/custom_text_field.dart';

/// Prompts for a new draft name. Returns trimmed text or `null` when cancelled.
Future<String?> showRenameDraftDialog({
  required BuildContext context,
  required String initialName,
  String title = 'Rename draft',
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _RenameDraftDialog(
      initialName: initialName,
      title: title,
    ),
  );
}

class _RenameDraftDialog extends StatefulWidget {
  const _RenameDraftDialog({
    required this.initialName,
    required this.title,
  });

  final String initialName;
  final String title;

  @override
  State<_RenameDraftDialog> createState() => _RenameDraftDialogState();
}

class _RenameDraftDialogState extends State<_RenameDraftDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: CustomTextField(
        label: 'Name',
        controller: _controller,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _controller.text.trim().isEmpty ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
