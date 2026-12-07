import 'dart:async';

import 'package:flutter/material.dart';

// Draft and saved checklists use the same label clearance and action spacing.
class ChecklistEntry extends StatefulWidget {
  const ChecklistEntry({
    super.key,
    required this.fieldKey,
    required this.controller,
    required this.onAdd,
    required this.tooltip,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final FutureOr<void> Function() onAdd;
  final String tooltip;

  @override
  State<ChecklistEntry> createState() => _ChecklistEntryState();
}

class _ChecklistEntryState extends State<ChecklistEntry> {
  final _focus = FocusNode();
  bool _submitting = false;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = widget.controller.value;
    if (_submitting ||
        value.text.trim().isEmpty ||
        (value.isComposingRangeValid && !value.composing.isCollapsed)) {
      return;
    }
    _submitting = true;
    try {
      await widget.onAdd();
      if (!mounted || !_focus.hasFocus) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_focus.hasFocus) return;
        unawaited(
          Scrollable.ensureVisible(
            context,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          ),
        );
      });
    } finally {
      _submitting = false;
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            key: widget.fieldKey,
            controller: widget.controller,
            focusNode: _focus,
            decoration: const InputDecoration(labelText: 'New checklist item'),
            // Done submits the row and leaves the keyboard ready for the next.
            onEditingComplete: () {},
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: widget.tooltip,
          onPressed: _submit,
          icon: const Icon(Icons.add),
        ),
      ],
    ),
  );
}
