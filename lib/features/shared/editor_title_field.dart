import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared wrapped display for a single-line title in planner editors.
class EditorTitleField extends StatelessWidget {
  const EditorTitleField({
    super.key,
    required this.controller,
    this.autofocus = false,
    this.errorText,
    this.fieldKey,
  });

  final TextEditingController controller;
  final bool autofocus;
  final String? errorText;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) => TextField(
    key: fieldKey,
    controller: controller,
    autofocus: autofocus,
    minLines: 1,
    maxLines: 3,
    keyboardType: TextInputType.text,
    textInputAction: TextInputAction.done,
    inputFormatters: [FilteringTextInputFormatter.singleLineFormatter],
    decoration: InputDecoration(labelText: 'Title *', errorText: errorText),
  );
}
