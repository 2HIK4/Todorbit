import 'package:flutter/material.dart';

import '../shared/app_theme_tokens.dart';
import 'calendar_models.dart';

typedef CalendarImportStyle = ({
  Color fill,
  Color border,
  Color accent,
  Color foreground,
  IconData icon,
});

/// Resolves semantic import-preview styling independent of the user's accent
/// palette so neutral/Graphite themes still show unmistakable proposed vs
/// existing distinction. Returns null for ordinary live calendar items.
CalendarImportStyle? resolveCalendarImportStyle(
  BuildContext context,
  CalendarItem item,
) {
  if (item.origin == CalendarItemOrigin.live) return null;
  final tokens = TodorbitThemeTokens.of(context);
  if (item.origin == CalendarItemOrigin.existing) {
    return (
      fill: tokens.importExistingFill,
      border: tokens.importExistingBorder,
      accent: tokens.importExistingBorder,
      foreground: tokens.importExistingForeground,
      icon: Icons.lock_outline,
    );
  }
  if (item.hasBlockingError) {
    return (
      fill: tokens.importErrorFill,
      border: tokens.importErrorAccent,
      accent: tokens.importErrorAccent,
      foreground: Theme.of(context).colorScheme.onSurface,
      icon: Icons.error_outline,
    );
  }
  if (item.hasDraftIssue) {
    return (
      fill: tokens.importWarningFill,
      border: tokens.importWarningAccent,
      accent: tokens.importWarningAccent,
      foreground: Theme.of(context).colorScheme.onSurface,
      icon: Icons.warning_amber_rounded,
    );
  }
  return (
    fill: tokens.importProposedFill,
    border: tokens.importProposedBorder,
    accent: tokens.importProposedAccent,
    foreground: tokens.importProposedForeground,
    icon: Icons.add_circle_outline,
  );
}

/// Display dates only. Calendar queries and recurrence use their existing date keys.
String calendarPeriodLabel(
  MaterialLocalizations local,
  DateTime date, {
  DateTime? weekStart,
  bool month = false,
}) {
  if (month) return local.formatMonthYear(date);
  if (weekStart == null) return local.formatFullDate(date);
  final end = DateTime(weekStart.year, weekStart.month, weekStart.day + 6);
  final beginLabel = weekStart.year == end.year
      ? local.formatShortMonthDay(weekStart)
      : local.formatShortDate(weekStart);
  return '$beginLabel – ${local.formatShortDate(end)}';
}

bool calendarUses24HourClock(BuildContext context) =>
    switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS => MediaQuery.alwaysUse24HourFormatOf(context),
      _ => true,
    };

String calendarTimeLabel(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: calendarUses24HourClock(context),
    );

class CalendarHourLabel extends StatelessWidget {
  const CalendarHourLabel(this.hour, {super.key});

  final int hour;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          calendarTimeLabel(context, DateTime(2000, 1, 1, hour)),
          maxLines: 1,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
