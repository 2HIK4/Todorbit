import 'package:flutter/material.dart';

import '../../domain/appearance.dart';

/// Semantic design tokens for Todorbit UI components, extending ThemeData.
@immutable
class TodorbitThemeTokens extends ThemeExtension<TodorbitThemeTokens> {
  const TodorbitThemeTokens({
    required this.priorityNone,
    required this.priorityLow,
    required this.priorityMedium,
    required this.priorityHigh,
    required this.statusNotStarted,
    required this.statusInProgress,
    required this.statusWaiting,
    required this.statusOnHold,
    required this.statusCompleted,
    required this.statusCancelled,
    required this.importProposedAccent,
    required this.importProposedFill,
    required this.importProposedBorder,
    required this.importProposedForeground,
    required this.importExistingFill,
    required this.importExistingBorder,
    required this.importExistingForeground,
    required this.importWarningAccent,
    required this.importWarningFill,
    required this.importErrorAccent,
    required this.importErrorFill,
    required this.importExcludedFill,
    required this.importExcludedBorder,
  });

  static TodorbitThemeTokens of(BuildContext context) {
    final ext = Theme.of(context).extension<TodorbitThemeTokens>();
    if (ext != null) return ext;
    return Theme.of(context).brightness == Brightness.dark
        ? TodorbitThemeTokens.dark()
        : TodorbitThemeTokens.light();
  }

  final Color priorityNone;
  final Color priorityLow;
  final Color priorityMedium;
  final Color priorityHigh;

  final Color statusNotStarted;
  final Color statusInProgress;
  final Color statusWaiting;
  final Color statusOnHold;
  final Color statusCompleted;
  final Color statusCancelled;

  final Color importProposedAccent;
  final Color importProposedFill;
  final Color importProposedBorder;
  final Color importProposedForeground;
  final Color importExistingFill;
  final Color importExistingBorder;
  final Color importExistingForeground;
  final Color importWarningAccent;
  final Color importWarningFill;
  final Color importErrorAccent;
  final Color importErrorFill;
  final Color importExcludedFill;
  final Color importExcludedBorder;

  static TodorbitThemeTokens fromPalette(
    Brightness brightness,
    ThemePalette palette,
  ) {
    final isDark = brightness == Brightness.dark;
    final base = isDark
        ? TodorbitThemeTokens.dark()
        : TodorbitThemeTokens.light();
    final info = palette['info'];
    final surface = palette['surface'];
    final isDefaultInfo =
        info.toARGB32() == base.importProposedAccent.toARGB32();
    if (isDefaultInfo) {
      return base;
    }
    final fill = Color.lerp(surface, info, isDark ? 0.28 : 0.22)!;
    final border = Color.lerp(info, surface, isDark ? 0.10 : 0.08)!;
    final foreground = _accessibleForegroundFor(fill, info);
    return base.copyWith(
      importProposedAccent: info,
      importProposedFill: fill,
      importProposedBorder: border,
      importProposedForeground: foreground,
    );
  }

  static Color _accessibleForegroundFor(Color fill, Color accent) {
    final fillLum = fill.computeLuminance();
    final darkCandidate = Color.lerp(accent, Colors.black, 0.78)!;
    final lightCandidate = Color.lerp(accent, Colors.white, 0.88)!;
    final darkRatio =
        (fillLum + 0.05) / (darkCandidate.computeLuminance() + 0.05);
    final lightRatio =
        (lightCandidate.computeLuminance() + 0.05) / (fillLum + 0.05);
    if (darkRatio >= lightRatio) {
      return darkRatio >= 4.5 ? darkCandidate : Colors.black;
    }
    return lightRatio >= 4.5 ? lightCandidate : Colors.white;
  }

  factory TodorbitThemeTokens.light() => const TodorbitThemeTokens(
    priorityNone: Color(0xFF757575),
    priorityLow: Color(0xFF2E7D32),
    priorityMedium: Color(0xFFF57C00),
    priorityHigh: Color(0xFFD32F2F),
    statusNotStarted: Color(0xFF757575),
    statusInProgress: Color(0xFF1976D2),
    statusWaiting: Color(0xFF435A86),
    statusOnHold: Color(0xFFF57C00),
    statusCompleted: Color(0xFF388E3C),
    statusCancelled: Color(0xFF9E9E9E),
    importProposedAccent: Color(0xFF0E62D0),
    importProposedFill: Color(0xFFDCEBFF),
    importProposedBorder: Color(0xFF1A73E8),
    importProposedForeground: Color(0xFF0A2540),
    importExistingFill: Color(0xFFECEEF1),
    importExistingBorder: Color(0xFFC2C7D0),
    importExistingForeground: Color(0xFF4A4F57),
    importWarningAccent: Color(0xFFB86B00),
    importWarningFill: Color(0xFFFFF0D4),
    importErrorAccent: Color(0xFFC62828),
    importErrorFill: Color(0xFFFDE3E3),
    importExcludedFill: Color(0xFFF3F4F6),
    importExcludedBorder: Color(0xFFD3D7DF),
  );

  factory TodorbitThemeTokens.dark() => const TodorbitThemeTokens(
    priorityNone: Color(0xFF9E9E9E),
    priorityLow: Color(0xFF81C784),
    priorityMedium: Color(0xFFFFB74D),
    priorityHigh: Color(0xFFE57373),
    statusNotStarted: Color(0xFF9E9E9E),
    statusInProgress: Color(0xFF64B5F6),
    statusWaiting: Color(0xFFA8BDEB),
    statusOnHold: Color(0xFFFFB74D),
    statusCompleted: Color(0xFF81C784),
    statusCancelled: Color(0xFF757575),
    importProposedAccent: Color(0xFF56A8FF),
    importProposedFill: Color(0xFF163B66),
    importProposedBorder: Color(0xFF5BA8FF),
    importProposedForeground: Color(0xFFEAF3FF),
    importExistingFill: Color(0xFF2B2C30),
    importExistingBorder: Color(0xFF4B4D54),
    importExistingForeground: Color(0xFFB6BAC2),
    importWarningAccent: Color(0xFFF5B841),
    importWarningFill: Color(0xFF473412),
    importErrorAccent: Color(0xFFFF7B8E),
    importErrorFill: Color(0xFF521B26),
    importExcludedFill: Color(0xFF232428),
    importExcludedBorder: Color(0xFF3E4046),
  );

  @override
  TodorbitThemeTokens copyWith({
    Color? priorityNone,
    Color? priorityLow,
    Color? priorityMedium,
    Color? priorityHigh,
    Color? statusNotStarted,
    Color? statusInProgress,
    Color? statusWaiting,
    Color? statusOnHold,
    Color? statusCompleted,
    Color? statusCancelled,
    Color? importProposedAccent,
    Color? importProposedFill,
    Color? importProposedBorder,
    Color? importProposedForeground,
    Color? importExistingFill,
    Color? importExistingBorder,
    Color? importExistingForeground,
    Color? importWarningAccent,
    Color? importWarningFill,
    Color? importErrorAccent,
    Color? importErrorFill,
    Color? importExcludedFill,
    Color? importExcludedBorder,
  }) {
    return TodorbitThemeTokens(
      priorityNone: priorityNone ?? this.priorityNone,
      priorityLow: priorityLow ?? this.priorityLow,
      priorityMedium: priorityMedium ?? this.priorityMedium,
      priorityHigh: priorityHigh ?? this.priorityHigh,
      statusNotStarted: statusNotStarted ?? this.statusNotStarted,
      statusInProgress: statusInProgress ?? this.statusInProgress,
      statusWaiting: statusWaiting ?? this.statusWaiting,
      statusOnHold: statusOnHold ?? this.statusOnHold,
      statusCompleted: statusCompleted ?? this.statusCompleted,
      statusCancelled: statusCancelled ?? this.statusCancelled,
      importProposedAccent: importProposedAccent ?? this.importProposedAccent,
      importProposedFill: importProposedFill ?? this.importProposedFill,
      importProposedBorder: importProposedBorder ?? this.importProposedBorder,
      importProposedForeground:
          importProposedForeground ?? this.importProposedForeground,
      importExistingFill: importExistingFill ?? this.importExistingFill,
      importExistingBorder: importExistingBorder ?? this.importExistingBorder,
      importExistingForeground:
          importExistingForeground ?? this.importExistingForeground,
      importWarningAccent: importWarningAccent ?? this.importWarningAccent,
      importWarningFill: importWarningFill ?? this.importWarningFill,
      importErrorAccent: importErrorAccent ?? this.importErrorAccent,
      importErrorFill: importErrorFill ?? this.importErrorFill,
      importExcludedFill: importExcludedFill ?? this.importExcludedFill,
      importExcludedBorder: importExcludedBorder ?? this.importExcludedBorder,
    );
  }

  /// Returns the semantic color corresponding to the numeric priority level (0-3).
  Color colorForPriority(int priority) {
    switch (priority) {
      case 3:
        return priorityHigh;
      case 2:
        return priorityMedium;
      case 1:
        return priorityLow;
      default:
        return priorityNone;
    }
  }

  @override
  TodorbitThemeTokens lerp(
    ThemeExtension<TodorbitThemeTokens>? other,
    double t,
  ) {
    if (other is! TodorbitThemeTokens) return this;
    return TodorbitThemeTokens(
      priorityNone: Color.lerp(priorityNone, other.priorityNone, t)!,
      priorityLow: Color.lerp(priorityLow, other.priorityLow, t)!,
      priorityMedium: Color.lerp(priorityMedium, other.priorityMedium, t)!,
      priorityHigh: Color.lerp(priorityHigh, other.priorityHigh, t)!,
      statusNotStarted: Color.lerp(
        statusNotStarted,
        other.statusNotStarted,
        t,
      )!,
      statusInProgress: Color.lerp(
        statusInProgress,
        other.statusInProgress,
        t,
      )!,
      statusWaiting: Color.lerp(statusWaiting, other.statusWaiting, t)!,
      statusOnHold: Color.lerp(statusOnHold, other.statusOnHold, t)!,
      statusCompleted: Color.lerp(statusCompleted, other.statusCompleted, t)!,
      statusCancelled: Color.lerp(statusCancelled, other.statusCancelled, t)!,
      importProposedAccent: Color.lerp(
        importProposedAccent,
        other.importProposedAccent,
        t,
      )!,
      importProposedFill: Color.lerp(
        importProposedFill,
        other.importProposedFill,
        t,
      )!,
      importProposedBorder: Color.lerp(
        importProposedBorder,
        other.importProposedBorder,
        t,
      )!,
      importProposedForeground: Color.lerp(
        importProposedForeground,
        other.importProposedForeground,
        t,
      )!,
      importExistingFill: Color.lerp(
        importExistingFill,
        other.importExistingFill,
        t,
      )!,
      importExistingBorder: Color.lerp(
        importExistingBorder,
        other.importExistingBorder,
        t,
      )!,
      importExistingForeground: Color.lerp(
        importExistingForeground,
        other.importExistingForeground,
        t,
      )!,
      importWarningAccent: Color.lerp(
        importWarningAccent,
        other.importWarningAccent,
        t,
      )!,
      importWarningFill: Color.lerp(
        importWarningFill,
        other.importWarningFill,
        t,
      )!,
      importErrorAccent: Color.lerp(
        importErrorAccent,
        other.importErrorAccent,
        t,
      )!,
      importErrorFill: Color.lerp(importErrorFill, other.importErrorFill, t)!,
      importExcludedFill: Color.lerp(
        importExcludedFill,
        other.importExcludedFill,
        t,
      )!,
      importExcludedBorder: Color.lerp(
        importExcludedBorder,
        other.importExcludedBorder,
        t,
      )!,
    );
  }
}
