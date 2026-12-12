import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_motion.dart';
import 'app_spacing.dart';

// Draft and saved checklists use the same label clearance and action spacing.
class ChecklistEntry extends StatefulWidget {
  const ChecklistEntry({
    super.key,
    required this.fieldKey,
    required this.controller,
    required this.onAdd,
    required this.tooltip,
    this.onChanged,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final FutureOr<void> Function() onAdd;
  final String tooltip;
  final ValueChanged<String>? onChanged;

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

  bool get _desktop => switch (Theme.of(context).platform) {
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => false,
    _ => true,
  };

  KeyEventResult _handleEnter(FocusNode node, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (!_desktop ||
        (event.logicalKey != LogicalKeyboardKey.enter &&
            event.logicalKey != LogicalKeyboardKey.numpadEnter) ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }

    final value = widget.controller.value;
    if (value.isComposingRangeValid && !value.composing.isCollapsed) {
      // Keep the keystroke available to the platform IME.
      return KeyEventResult.skipRemainingHandlers;
    }
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      if (keyboard.isShiftPressed) {
        final selection = value.selection.isValid
            ? value.selection
            : TextSelection.collapsed(offset: value.text.length);
        widget.controller.value = TextEditingValue(
          text: value.text.replaceRange(selection.start, selection.end, '\n'),
          selection: TextSelection.collapsed(offset: selection.start + 1),
        );
        widget.onChanged?.call(widget.controller.text);
      } else if (event is KeyDownEvent) {
        unawaited(_submit());
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final motion = AppMotion.style(context);
    final field = Focus(
      canRequestFocus: false,
      onKeyEvent: _handleEnter,
      child: TextField(
        key: widget.fieldKey,
        groupId: _focus,
        controller: widget.controller,
        focusNode: _focus,
        minLines: 1,
        maxLines: 3,
        keyboardType: TextInputType.multiline,
        textInputAction: _desktop
            ? TextInputAction.done
            : TextInputAction.newline,
        decoration: const InputDecoration(labelText: 'New item'),
        onChanged: widget.onChanged,
        onEditingComplete: () {},
        onSubmitted: (_) => _submit(),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.related),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: MediaQuery.disableAnimationsOf(context)
                ? field
                : AnimatedSize(
                    duration: motion.duration!,
                    curve: motion.curve ?? Curves.linear,
                    alignment: Alignment.topCenter,
                    child: field,
                  ),
          ),
          const SizedBox(width: AppSpacing.gap),
          TextFieldTapRegion(
            groupId: _focus,
            child: IconButton(
              tooltip: widget.tooltip,
              onPressed: _submit,
              icon: const Icon(Icons.add),
            ),
          ),
        ],
      ),
    );
  }
}
