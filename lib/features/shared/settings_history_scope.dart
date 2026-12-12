import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Drops text focus on primary outside presses within an editor, while leaving
/// touch scrolling and editing controls on mobile to Flutter's default action.
class EditorTextFocus extends StatelessWidget {
  const EditorTextFocus({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    return Actions(
      actions: {
        EditableTextTapOutsideIntent:
            CallbackAction<EditableTextTapOutsideIntent>(
              onInvoke: (intent) {
                final event = intent.pointerDownEvent;
                final mobileTouch =
                    event.kind == PointerDeviceKind.touch &&
                    (platform == TargetPlatform.android ||
                        platform == TargetPlatform.iOS ||
                        platform == TargetPlatform.fuchsia);
                if (!mobileTouch && event.buttons == kPrimaryButton) {
                  intent.focusNode.unfocus();
                }
                return null;
              },
            ),
      },
      child: child,
    );
  }
}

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
    this.canUndo,
    this.redo,
    this.focusNode,
    this.autofocus = true,
    required this.child,
  });
  final VoidCallback undo;
  final bool Function()? canUndo;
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
        final shift = HardwareKeyboard.instance.isShiftPressed;
        if (!shift && canUndo?.call() == false) return KeyEventResult.ignored;
        final action = shift ? redo : undo;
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
