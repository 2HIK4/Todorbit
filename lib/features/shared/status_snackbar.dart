import 'package:flutter/material.dart';

import 'app_spacing.dart';

enum NotificationType { success, info, warning, error }

Duration notificationDuration(NotificationType type) => switch (type) {
  NotificationType.success => const Duration(seconds: 3),
  NotificationType.info => const Duration(seconds: 4),
  NotificationType.warning => const Duration(seconds: 5),
  NotificationType.error => const Duration(seconds: 7),
};

Duration statusReadingDuration(
  BuildContext context,
  String message,
  NotificationType type,
) {
  final base = notificationDuration(type).inSeconds;
  final length = message.runes.length;
  final readingSeconds = length <= 140
      ? base
      : (length / 12).ceil().clamp(base, 30);
  return Duration(
    seconds: MediaQuery.accessibleNavigationOf(context)
        ? readingSeconds * 2
        : readingSeconds,
  );
}

/// Short confirmation only; required decisions keep their own actionable UI.
SnackBar transientStatusSnackBar(
  BuildContext context,
  String message, {
  NotificationType type = NotificationType.info,
  Key? key,
  SnackBarAction? action,
  double? width,
  VoidCallback? onVisible,
}) {
  final theme = Theme.of(context);
  final isError = type == NotificationType.error;
  final isWarning = type == NotificationType.warning;

  return SnackBar(
    key: key,
    persist: false,
    action: action,
    width: width,
    onVisible: onVisible,
    showCloseIcon: isError || isWarning,
    closeIconColor: isError
        ? theme.colorScheme.onErrorContainer
        : isWarning
        ? theme.colorScheme.onTertiaryContainer
        : theme.colorScheme.onSurface,
    behavior: SnackBarBehavior.floating,
    hitTestBehavior: width == null ? null : HitTestBehavior.deferToChild,
    backgroundColor: isError
        ? theme.colorScheme.errorContainer
        : isWarning
        ? theme.colorScheme.tertiaryContainer
        : theme.colorScheme.surfaceContainerHigh,
    elevation: 2,
    margin: width == null ? const EdgeInsets.all(AppSpacing.related) : null,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.surface),
      side: BorderSide(
        color: isError
            ? theme.colorScheme.error
            : isWarning
            ? theme.colorScheme.tertiary
            : theme.colorScheme.outlineVariant,
      ),
    ),
    duration: statusReadingDuration(context, message, type),
    content: Text(
      message,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: isError
            ? theme.colorScheme.onErrorContainer
            : isWarning
            ? theme.colorScheme.onTertiaryContainer
            : theme.colorScheme.onSurface,
      ),
    ),
  );
}

/// A floating status message sized to its copy and action, with room to wrap
/// on small workspaces or with enlarged text.
SnackBar compactActionSnackBar(
  BuildContext context, {
  required String message,
  required String actionLabel,
  required VoidCallback onPressed,
  VoidCallback? onVisible,
}) {
  final theme = Theme.of(context);
  double textWidth(String value, TextStyle? style) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  final contentWidth = textWidth(message, theme.textTheme.bodyMedium);
  final actionWidth = textWidth(actionLabel, theme.textTheme.labelLarge);
  final scaffoldWidth = Scaffold.maybeOf(context)?.context.size?.width;
  final availableWidth =
      (scaffoldWidth ?? MediaQuery.widthOf(context)) - 2 * AppSpacing.related;
  final preferredWidth = contentWidth + actionWidth + 4 * AppSpacing.content;
  return transientStatusSnackBar(
    context,
    message,
    width: preferredWidth
        .clamp(0.0, availableWidth.clamp(0.0, AppLayout.panelWideWidth))
        .ceilToDouble(),
    action: SnackBarAction(
      label: actionLabel,
      textColor: theme.colorScheme.primary,
      onPressed: onPressed,
    ),
    onVisible: onVisible,
  );
}

/// Replaces stale temporary feedback rather than queueing messages after it.
void showTransientStatus(
  BuildContext context,
  String message, {
  NotificationType type = NotificationType.info,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.clearSnackBars();
  messenger.removeCurrentSnackBar();
  messenger.showSnackBar(transientStatusSnackBar(context, message, type: type));
}
