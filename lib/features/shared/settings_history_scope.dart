import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

bool get hasEditableTextFocus {
  final editing = FocusManager.instance.primaryFocus?.context;
  return editing != null &&
      (editing.widget is EditableText ||
          editing.findAncestorWidgetOfExactType<EditableText>() != null);
}

/// Lets the focused EditableText retain its platform undo/redo bindings.
class SettingsHistoryScope extends StatelessWidget {
  const SettingsHistoryScope({
    super.key,
    required this.undo,
    this.redo,
    this.focusNode,
    this.autofocus = true,
    required this.child,
  });
  final VoidCallback undo;
  final VoidCallback? redo;
  final FocusNode? focusNode;
  final bool autofocus;
  final Widget child;
  @override
  Widget build(BuildContext context) => Focus(
    autofocus: autofocus,
    focusNode: focusNode,
    onKeyEvent: (_, event) {
      if (event is! KeyDownEvent ||
          !HardwareKeyboard.instance.isControlPressed) {
        return KeyEventResult.ignored;
      }
      if (hasEditableTextFocus) return KeyEventResult.ignored;
      if (event.logicalKey == LogicalKeyboardKey.keyZ) {
        final action = HardwareKeyboard.instance.isShiftPressed ? redo : undo;
        if (action == null) return KeyEventResult.ignored;
        action();
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyY && redo != null) {
        redo!();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: child,
  );
}
