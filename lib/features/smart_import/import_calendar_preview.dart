import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/life_repository.dart';
import '../../domain/models.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_draft.dart';
import '../../domain/smart_import/import_plan.dart';
import '../calendar/agenda_date_grid.dart';
import '../calendar/calendar_config.dart';
import '../calendar/calendar_contracts.dart';
import '../calendar/calendar_day_view.dart';
import '../calendar/calendar_interaction_controller.dart';
import '../calendar/calendar_models.dart';
import '../calendar/calendar_month_view.dart';
import '../calendar/calendar_presentation.dart';
import '../calendar/calendar_week_view.dart';
import '../shared/app_spacing.dart';
import '../shared/app_theme_tokens.dart';
import '../shared/status_notice.dart';
import 'import_preview_support.dart';

class ImportCalendarPreview extends StatefulWidget {
  const ImportCalendarPreview({
    super.key,
    required this.draft,
    required this.plan,
    required this.readExisting,
    required this.onEdit,
    required this.onAdd,
    required this.onSchedule,
    required this.onMove,
    required this.onMoveDay,
    required this.firstWeekday,
    required this.liveRevision,
    required this.busy,
    required this.enabled,
    this.preferredMode,
    this.categories = const [],
    this.active = true,
  });

  final ImportDraft draft;
  final ImportPlan plan;
  final Future<ImportCalendarContext> Function(ImportDayRange) readExisting;
  final ValueChanged<ImportReviewRow> onEdit;
  final void Function(ImportKind, DateTime) onAdd;
  final void Function(ImportReviewRow?, DateTime?) onSchedule;
  final Future<void> Function(CalendarDraftRef, DateTime, DateTime) onMove;
  final void Function(CalendarDraftRef, String, DateTime) onMoveDay;
  final int firstWeekday;
  final int liveRevision;
  final bool busy;
  final bool enabled;
  final bool active;
  final String? preferredMode;
  final List<Category> categories;

  @override
  State<ImportCalendarPreview> createState() => _ImportCalendarPreviewState();
}

class _ImportCalendarPreviewState extends State<ImportCalendarPreview> {
  static const config = CalendarAppearanceConfiguration();
  final interaction = CalendarInteractionController(config: config);
  final _gestureFocus = FocusNode(
    debugLabel: 'Smart Import Calendar gesture',
    skipTraversal: true,
  );
  late DateTime day = _initialDay();
  late CalendarMode mode =
      CalendarMode.values
          .where((item) => item.name == widget.preferredMode)
          .firstOrNull ??
      CalendarMode.week;
  bool showExisting = true;
  bool showUnscheduled = false;
  String? _window;
  Future<ImportCalendarContext>? _context;
  ImportPlan? _cachedPlan;
  ImportCalendarContext? _cachedContext;
  String? _cachedWindow;
  bool? _cachedVisibility;
  Map<DateTime, List<CalendarItem>> _cachedDays = {};

  @override
  void initState() {
    super.initState();
    interaction.addListener(_focusActiveGesture);
  }

  void _focusActiveGesture() {
    if (widget.active &&
        interaction.gestureKind != CalendarGestureKind.none &&
        !_gestureFocus.hasFocus) {
      _gestureFocus.requestFocus();
    }
  }

  DateTime _initialDay() {
    for (final row in widget.plan.included) {
      final instant = row.instant('startsAt');
      if (instant != null) {
        final date = DateUtils.dateOnly(instant.toLocal());
        if (_supportedDay(date)) return date;
      }
    }
    for (final row in widget.plan.included) {
      final text = row.text('scheduledDay') ?? row.text('deadline');
      if (text != null && parseImportDay(text) != null) {
        return DateTime.parse(text);
      }
    }
    return DateUtils.dateOnly(DateTime.now());
  }

  @override
  void didUpdateWidget(covariant ImportCalendarPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.liveRevision != widget.liveRevision ||
        oldWidget.firstWeekday != widget.firstWeekday) {
      _window = null;
    }
    if (oldWidget.draft.revision != widget.draft.revision ||
        !widget.enabled ||
        oldWidget.active && !widget.active) {
      // The specific source revision also travels with a drop or timed gesture.
      if (interaction.gestureKind != CalendarGestureKind.none) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted &&
              (!widget.enabled ||
                  !widget.active ||
                  interaction.activeItem?.draftRef?.revision !=
                      widget.draft.revision)) {
            interaction.forceCancel();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    interaction.dispose();
    _gestureFocus.dispose();
    super.dispose();
  }

  DateTime _shift(DateTime value, int days) =>
      DateTime(value.year, value.month, value.day + days);
  DateTime _weekStart(DateTime date) =>
      _shift(date, -((date.weekday - widget.firstWeekday + 7) % 7));

  bool _supportedDay(DateTime date) => date.year >= 1 && date.year <= 9999;

  List<DateTime> _days() {
    if (mode == CalendarMode.day) return [day];
    if (mode == CalendarMode.week) {
      final first = _weekStart(day);
      return List.generate(
        7,
        (index) => _shift(first, index),
      ).where(_supportedDay).toList();
    }
    final first = DateTime(day.year, day.month);
    final offset = (first.weekday - widget.firstWeekday + 7) % 7;
    final count =
        ((offset + DateUtils.getDaysInMonth(day.year, day.month)) / 7).ceil() *
        7;
    return List.generate(
      count,
      (index) => _shift(first, index - offset),
    ).where(_supportedDay).toList();
  }

  void _go(DateTime next, {CalendarMode? nextMode, bool gesture = false}) {
    if (!_supportedDay(next)) return;
    if (!gesture) interaction.forceCancel();
    setState(() {
      day = DateUtils.dateOnly(next);
      if (nextMode != null) mode = nextMode;
    });
  }

  void _navigate(int direction, {bool gesture = false}) {
    final next = switch (mode) {
      CalendarMode.day => _shift(day, direction),
      CalendarMode.week => _shift(day, 7 * direction),
      CalendarMode.month => DateTime(day.year, day.month + direction),
    };
    _go(next, gesture: gesture);
  }

  ImportReviewRow? _resolve(CalendarDraftRef? ref) {
    if (ref == null ||
        widget.busy ||
        !widget.enabled ||
        !widget.active ||
        ref.revision != widget.draft.revision ||
        ref.index < 0 ||
        ref.index >= widget.plan.rows.length) {
      return null;
    }
    final row = widget.plan.rows[ref.index];
    return row.included && row.id == ref.localId ? row : null;
  }

  CalendarDraftRef _ref(ImportReviewRow row) =>
      (revision: widget.draft.revision, index: row.index, localId: row.id);

  Future<void> _finish() async {
    final proposed = interaction.takeDraftInterval();
    if (proposed != null && _resolve(proposed.row) != null) {
      await widget.onMove(proposed.row, proposed.start, proposed.end);
    }
  }

  void _drop(CalendarItem item, DateTime date) {
    if (item.origin != CalendarItemOrigin.proposed) return;
    final ref = item.draftRef;
    final row = _resolve(ref);
    if (row == null || ref == null) return;
    if (item.subtitle == 'Unscheduled') {
      widget.onSchedule(row, date);
      return;
    }
    if (row.kind == ImportKind.task) {
      widget.onMoveDay(
        ref,
        item.subtitle == 'Deadline' ? 'deadline' : 'scheduledDay',
        date,
      );
      return;
    }
    final start = row.instant('startsAt')?.toLocal();
    final end = row.instant('endsAt')?.toLocal();
    if (start == null || end == null) return;
    final next = DateTime(
      date.year,
      date.month,
      date.day,
      start.hour,
      start.minute,
      start.second,
      start.millisecond,
      start.microsecond,
    );
    unawaited(widget.onMove(ref, next, next.add(end.difference(start))));
  }

  void _tap(CalendarItem item) {
    if (item.origin != CalendarItemOrigin.proposed) return;
    final row = _resolve(item.draftRef);
    if (row != null) widget.onEdit(row);
  }

  Future<void> _addAt(DateTime date, Offset point) async {
    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (overlay == null || widget.busy || !widget.enabled) return;
    final at = overlay.globalToLocal(point);
    final action = await showMenu<ImportKind>(
      context: context,
      useRootNavigator: false,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(at.dx, at.dy, 0, 0),
        overlay.size,
      ),
      items: const [
        PopupMenuItem(
          value: ImportKind.event,
          child: Text('Add proposed event'),
        ),
        PopupMenuItem(value: ImportKind.task, child: Text('Add planned task')),
        PopupMenuItem(value: ImportKind.session, child: Text('Schedule work')),
      ],
    );
    if (mounted && action != null && widget.enabled && !widget.busy) {
      if (action == ImportKind.session) {
        widget.onSchedule(null, date);
      } else {
        widget.onAdd(action, date);
      }
    }
  }

  Map<DateTime, List<CalendarItem>> _project(
    List<DateTime> days,
    ImportCalendarContext? live,
  ) {
    final window = '${localDate(days.first)}/${localDate(days.last)}';
    if (_cachedWindow == window &&
        identical(_cachedPlan, widget.plan) &&
        identical(_cachedContext, live) &&
        _cachedVisibility == showExisting) {
      return _cachedDays;
    }
    final result = {for (final date in days) date: <CalendarItem>[]};
    final byKey = {for (final date in days) localDate(date): date};
    final errors = {
      for (final item in widget.plan.diagnostics)
        if (item.severity == ImportSeverity.error) item.row,
    };
    final issues = {
      for (final item in widget.plan.diagnostics)
        if (item.severity != ImportSeverity.info) item.row,
    };
    final byId = {for (final row in widget.plan.rows) row.id: row};
    final categoryColors = {
      for (final item in widget.categories) item.id: item.eventColor,
    };

    void dateOnly(CalendarItem item, String? key) {
      final date = byKey[key];
      if (date != null) result[date]!.add(item);
    }

    void timed(CalendarItem item) {
      final start = item.startsAt!;
      final end = item.endsAt!;
      if (end.isAfter(start)) {
        var first = DateUtils.dateOnly(start);
        if (first.isBefore(days.first)) first = days.first;
        for (
          var date = first;
          !date.isAfter(days.last) && date.isBefore(end);
          date = _shift(date, 1)
        ) {
          result[date]?.add(item);
        }
      }
    }

    for (final row in widget.plan.commitments(
      ImportDayRange(localDate(days.first), localDate(days.last)),
    )) {
      final title = importRowLabel(row, widget.plan);
      final category =
          row.text('categoryId') ??
          byId[row.text('projectId')]?.text('categoryId') ??
          byId[row.text('taskId')]?.text('categoryId');
      final color = categoryColors[widget.draft.content.destinations[category]];
      if (row.kind == ImportKind.task) {
        for (final (field, label) in [
          ('scheduledDay', 'Planned task'),
          ('deadline', 'Deadline'),
        ]) {
          dateOnly(
            CalendarItem(
              id: 'p:${row.index}:$field',
              title: title,
              kind: CalendarItemKind.task,
              subtitle: label,
              origin: CalendarItemOrigin.proposed,
              draftRef: _ref(row),
              hasDraftIssue: issues.contains(row.index),
              hasBlockingError: errors.contains(row.index),
              colorValue: color,
            ),
            row.text(field),
          );
        }
      } else {
        final start = row.instant('startsAt')?.toLocal();
        final end = row.instant('endsAt')?.toLocal();
        if (start != null && end != null) {
          timed(
            CalendarItem(
              id: 'p:${row.index}',
              title: title,
              kind: row.kind == ImportKind.event
                  ? CalendarItemKind.event
                  : CalendarItemKind.session,
              origin: CalendarItemOrigin.proposed,
              startsAt: start,
              endsAt: end,
              allDay: row.fields['allDay'] == true,
              draftRef: _ref(row),
              hasDraftIssue: issues.contains(row.index),
              hasBlockingError: errors.contains(row.index),
              colorValue: color,
            ),
          );
        }
      }
    }
    if (showExisting && live != null) {
      for (final task in live.tasks) {
        for (final (key, label) in [
          (task.scheduledDate, 'Planned task'),
          (task.deadlineDate, 'Deadline'),
        ]) {
          dateOnly(
            CalendarItem(
              id: 'e:${task.id}:$label',
              title: task.title,
              kind: CalendarItemKind.task,
              origin: CalendarItemOrigin.existing,
              subtitle: label,
            ),
            key,
          );
        }
      }
      for (final event in live.events) {
        timed(
          CalendarItem(
            id: 'e:${event.id}:${event.nominalDate ?? ''}',
            title: event.title,
            kind: CalendarItemKind.event,
            origin: CalendarItemOrigin.existing,
            startsAt: event.startsAt.toLocal(),
            endsAt: event.endsAt.toLocal(),
            allDay: event.allDay,
          ),
        );
      }
      for (final session in live.sessions) {
        timed(
          CalendarItem(
            id: 'e:${session.id}',
            title: live.sessionTitles[session.taskId] ?? 'Work session',
            kind: CalendarItemKind.session,
            origin: CalendarItemOrigin.existing,
            startsAt: session.startsAt.toLocal(),
            endsAt: session.endsAt.toLocal(),
          ),
        );
      }
    }
    _cachedWindow = window;
    _cachedPlan = widget.plan;
    _cachedContext = live;
    _cachedVisibility = showExisting;
    return _cachedDays = result;
  }

  Color _color(CalendarItem item) {
    final tokens = TodorbitThemeTokens.of(context);
    if (item.hasBlockingError) return tokens.importErrorAccent;
    if (item.hasDraftIssue) return tokens.importWarningAccent;
    if (item.readOnly) return tokens.importExistingBorder;
    return tokens.importProposedAccent;
  }

  Widget _legend(BuildContext context) {
    final tokens = TodorbitThemeTokens.of(context);
    final textTheme = Theme.of(context).textTheme;
    Widget pill({
      required IconData icon,
      required Color fill,
      required Color border,
      required Color foreground,
      required String label,
    }) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.content,
        vertical: AppSpacing.gap,
      ),
      child: Wrap(
        spacing: AppSpacing.gap,
        runSpacing: AppSpacing.gap,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (showExisting)
            pill(
              icon: Icons.lock_outline,
              fill: tokens.importExistingFill,
              border: tokens.importExistingBorder,
              foreground: tokens.importExistingForeground,
              label: 'Existing (read-only)',
            ),
          pill(
            icon: Icons.add_circle_outline,
            fill: tokens.importProposedFill,
            border: tokens.importProposedBorder,
            foreground: tokens.importProposedForeground,
            label: 'Proposed',
          ),
          pill(
            icon: Icons.warning_amber_rounded,
            fill: tokens.importWarningFill,
            border: tokens.importWarningAccent,
            foreground: onSurface,
            label: 'Warning',
          ),
          pill(
            icon: Icons.error_outline,
            fill: tokens.importErrorFill,
            border: tokens.importErrorAccent,
            foreground: onSurface,
            label: 'Blocking error',
          ),
          if (widget.plan.skipped > 0)
            pill(
              icon: Icons.visibility_off_outlined,
              fill: tokens.importExcludedFill,
              border: tokens.importExcludedBorder,
              foreground: tokens.importExistingForeground,
              label: '${widget.plan.skipped} excluded',
            ),
        ],
      ),
    );
  }

  Widget _agenda(
    Map<DateTime, List<CalendarItem>> items, {
    required Widget header,
    Widget? status,
  }) {
    final onDay = [...?items[day]]
      ..sort((a, b) => (a.startsAt ?? day).compareTo(b.startsAt ?? day));
    ({int events, int tasks, int sessions}) counts(DateTime date) {
      final rows = items[date] ?? const [];
      return (
        events: rows
            .where((item) => item.kind == CalendarItemKind.event)
            .length,
        tasks: rows.where((item) => item.kind == CalendarItemKind.task).length,
        sessions: rows
            .where((item) => item.kind == CalendarItemKind.session)
            .length,
      );
    }

    return ListView(
      key: const PageStorageKey('import-agenda'),
      padding: const EdgeInsets.only(bottom: AppSpacing.content),
      children: [
        header,
        const Divider(height: 1),
        ?status,
        if (mode != CalendarMode.day)
          AgendaDateGrid(
            selected: day,
            firstWeekday: widget.firstWeekday,
            isWeek: mode == CalendarMode.week,
            today: DateTime.now(),
            counts: counts,
            onSelected: _go,
          ),
        const SizedBox(height: AppSpacing.related),
        Text(
          MaterialLocalizations.of(context).formatFullDate(day),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (onDay.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.content),
            child: Text(
              'No proposed or visible existing commitments on this day.',
            ),
          ),
        for (final item in onDay)
          Builder(
            builder: (context) {
              final style = resolveCalendarImportStyle(context, item);
              return Semantics(
                label: item.semanticSummary,
                child: Card(
                  elevation: 0,
                  color: style?.fill,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color:
                          style?.border ??
                          Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  child: ListTile(
                    leading: Icon(
                      style?.icon ?? Icons.event_outlined,
                      color: style?.foreground,
                    ),
                    title: Text(
                      item.displayTitle,
                      style: TextStyle(
                        color: style?.foreground,
                        fontWeight: !item.readOnly ? FontWeight.w600 : null,
                      ),
                    ),
                    subtitle: Text(
                      '${item.originLabel ?? ''} · ${item.allDay
                          ? 'All day'
                          : item.isTimed
                          ? '${calendarTimeLabel(context, item.startsAt!)} – ${calendarTimeLabel(context, item.endsAt!)}'
                          : item.subtitle ?? 'Planned day'}',
                      style: TextStyle(
                        color: style?.foreground.withValues(alpha: 0.85),
                      ),
                    ),
                    onTap: item.readOnly || widget.busy
                        ? null
                        : () => _tap(item),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _desktop(Map<DateTime, List<CalendarItem>> items) => switch (mode) {
    CalendarMode.day => CalendarDayView(
      dayDate: day,
      items: items[day] ?? const [],
      config: config,
      interactionController: interaction,
      onItemTap: _tap,
      onSlotSecondaryTap: _addAt,
      onInteractionFinished: _finish,
      onNavigateDay: (direction) => _navigate(direction, gesture: true),
      onTaskDropped: _drop,
      colorResolver: _color,
    ),
    CalendarMode.week => CalendarWeekView(
      weekStart: _weekStart(day),
      selectedDate: day,
      itemsByDay: items,
      config: config,
      interactionController: interaction,
      onItemTap: _tap,
      onSlotSecondaryTap: _addAt,
      onDayHeaderTap: (date) => _go(date, nextMode: CalendarMode.day),
      onInteractionFinished: _finish,
      onNavigateWeek: (direction) => _navigate(direction, gesture: true),
      onTaskDropped: _drop,
      colorResolver: _color,
    ),
    CalendarMode.month => CalendarMonthView(
      selectedDate: day,
      firstWeekday: widget.firstWeekday,
      itemsByDay: items,
      config: config,
      onItemTap: _tap,
      onDayTap: (date) => _go(date, nextMode: CalendarMode.day),
      onItemDroppedOnDate: _drop,
      onShowDay: (date) => _go(date, nextMode: CalendarMode.day),
      onShowWeek: (date) => _go(date, nextMode: CalendarMode.week),
      onAddEvent: (date) => widget.onAdd(ImportKind.event, date),
      onAddTask: (date) => widget.onAdd(ImportKind.task, date),
      onAddSession: (date) => widget.onSchedule(null, date),
      colorResolver: _color,
    ),
  };

  Future<void> _openUnscheduled() async {
    final revision = widget.draft.revision;
    final chosen = await showModalBottomSheet<CalendarDraftRef>(
      context: context,
      useRootNavigator: false,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: FractionallySizedBox(
          heightFactor: 0.82,
          child: _Unscheduled(
            plan: widget.plan,
            onSchedule: (row) => Navigator.pop(context, (
              revision: revision,
              index: row.index,
              localId: row.id,
            )),
          ),
        ),
      ),
    );
    if (mounted) {
      final row = _resolve(chosen);
      if (row != null) widget.onSchedule(row, null);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final mobile = Theme.of(context).platform == TargetPlatform.android;
      final wide =
          !mobile && constraints.maxWidth >= AppLayout.breakpointMedium;
      final agenda =
          mobile || constraints.maxWidth < AppLayout.breakpointCompact;
      if (!widget.enabled) return const SizedBox.shrink();
      final days = _days();
      final range = ImportDayRange(localDate(days.first), localDate(days.last));
      final window = '${range.first}/${range.last}';
      if (_window != window && widget.active) {
        _window = window;
        _context = widget.readExisting(range);
      }

      final toolbar = Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.content,
          vertical: AppSpacing.small,
        ),
        child: Wrap(
          spacing: AppSpacing.gap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous calendar period',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => _navigate(-1),
            ),
            TextButton(
              child: Text(
                MaterialLocalizations.of(context).formatMonthYear(day),
              ),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  useRootNavigator: false,
                  initialDate: day,
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999, 12, 31),
                );
                if (mounted && picked != null) _go(picked);
              },
            ),
            IconButton(
              tooltip: 'Next calendar period',
              icon: const Icon(Icons.chevron_right),
              onPressed: () => _navigate(1),
            ),
            PopupMenuButton<CalendarMode>(
              tooltip: 'Calendar view mode',
              onSelected: (value) => _go(day, nextMode: value),
              itemBuilder: (_) => [
                for (final value in CalendarMode.values)
                  CheckedPopupMenuItem(
                    value: value,
                    checked: mode == value,
                    child: Text(switch (value) {
                      CalendarMode.day => 'Day',
                      CalendarMode.week => 'Week',
                      CalendarMode.month => 'Month',
                    }),
                  ),
              ],
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.related),
                child: Text(switch (mode) {
                  CalendarMode.day => 'Day',
                  CalendarMode.week => 'Week',
                  CalendarMode.month => 'Month',
                }),
              ),
            ),
            IconButton(
              tooltip: showExisting
                  ? 'Hide existing commitments'
                  : 'Show existing commitments',
              isSelected: showExisting,
              icon: const Icon(Icons.visibility_off_outlined),
              selectedIcon: const Icon(Icons.visibility_outlined),
              onPressed: () => setState(() => showExisting = !showExisting),
            ),
            TextButton.icon(
              icon: const Icon(Icons.schedule),
              label: const Text('Unscheduled'),
              onPressed: widget.busy
                  ? null
                  : wide
                  ? () => setState(() => showUnscheduled = !showUnscheduled)
                  : _openUnscheduled,
            ),
            PopupMenuButton<ImportKind>(
              enabled: !widget.busy,
              tooltip: 'Add to draft calendar',
              icon: const Icon(Icons.add),
              onSelected: (kind) => kind == ImportKind.session
                  ? widget.onSchedule(null, null)
                  : widget.onAdd(kind, day),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: ImportKind.event,
                  child: Text('Proposed event'),
                ),
                PopupMenuItem(
                  value: ImportKind.task,
                  child: Text('Planned task'),
                ),
                PopupMenuItem(
                  value: ImportKind.session,
                  child: Text('Work session'),
                ),
              ],
            ),
          ],
        ),
      );
      final calendar = FutureBuilder<ImportCalendarContext>(
        future: _context,
        builder: (context, snapshot) {
          final data = snapshot.connectionState == ConnectionState.done
              ? snapshot.data
              : null;
          final items = _project(days, data);
          final status = snapshot.hasError
              ? Column(
                  children: [
                    const StatusNotice(
                      title: 'Existing calendar unavailable',
                      message: 'Review still checks for conflicts.',
                      error: true,
                    ),
                    TextButton(
                      onPressed: () => setState(() => _window = null),
                      child: const Text('Reload calendar'),
                    ),
                  ],
                )
              : snapshot.connectionState == ConnectionState.waiting
              ? const LinearProgressIndicator()
              : null;
          if (agenda) {
            return _agenda(
              items,
              header: Column(
                mainAxisSize: MainAxisSize.min,
                children: [toolbar, _legend(context)],
              ),
              status: status,
            );
          }
          return Column(
            children: [
              _legend(context),
              const Divider(height: 1),
              ?status,
              Expanded(child: _desktop(items)),
            ],
          );
        },
      );
      return Focus(
        focusNode: _gestureFocus,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.escape &&
              interaction.gestureKind != CalendarGestureKind.none) {
            interaction.forceCancel();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: agenda
            ? calendar
            : Column(
                children: [
                  toolbar,
                  const Divider(height: 1),
                  Expanded(
                    child: Row(
                      children: [
                        if (wide && showUnscheduled) ...[
                          SizedBox(
                            width: AppLayout.panelMinWidth,
                            child: _Unscheduled(
                              plan: widget.plan,
                              onSchedule: (row) => widget.onSchedule(row, null),
                              dragItem: (row) => CalendarItem(
                                id: 'p:${row.index}:unscheduled',
                                title: importRowLabel(row, widget.plan),
                                kind: CalendarItemKind.task,
                                origin: CalendarItemOrigin.proposed,
                                draftRef: _ref(row),
                                subtitle: 'Unscheduled',
                              ),
                            ),
                          ),
                          const VerticalDivider(width: 1),
                        ],
                        Expanded(child: calendar),
                      ],
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

class _Unscheduled extends StatefulWidget {
  const _Unscheduled({
    required this.plan,
    required this.onSchedule,
    this.dragItem,
  });
  final ImportPlan plan;
  final ValueChanged<ImportReviewRow> onSchedule;
  final CalendarItem Function(ImportReviewRow)? dragItem;

  @override
  State<_Unscheduled> createState() => _UnscheduledState();
}

class _UnscheduledState extends State<_Unscheduled> {
  String search = '';
  bool estimates = false;
  @override
  Widget build(BuildContext context) {
    final rows = widget.plan.unscheduledTasks.where((row) {
      final status = row.text('status');
      return status != TaskStatus.completed.name &&
          status != TaskStatus.cancelled.name &&
          (!estimates || row.fields['estimateMinutes'] != null) &&
          importRowLabel(row, widget.plan).toLowerCase().contains(search);
    }).toList();
    final byId = {for (final row in widget.plan.rows) row.id: row};
    return ListView.builder(
      itemCount: rows.isEmpty ? 2 : rows.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.content),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unscheduled tasks',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.gap),
                Semantics(
                  identifier: 'smart_import.calendar.unscheduled.search',
                  child: TextField(
                    decoration: const InputDecoration(
                      labelText: 'Search tasks',
                    ),
                    onChanged: (value) =>
                        setState(() => search = value.trim().toLowerCase()),
                  ),
                ),
                FilterChip(
                  label: const Text('With estimates'),
                  selected: estimates,
                  onSelected: (value) => setState(() => estimates = value),
                ),
              ],
            ),
          );
        }
        if (rows.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.content),
            child: Text('No eligible tasks match.'),
          );
        }
        final row = rows[index - 1];
        final title = importRowLabel(row, widget.plan);
        final details = [
          if (row.fields['estimateMinutes'] case final int value) '$value min',
          if (row.text('deadline') case final String date) 'Due $date',
          if (byId[row.text('projectId')] case final ImportReviewRow project)
            project.title,
        ];
        final tile = ListTile(
          title: Text(title),
          subtitle: details.isEmpty ? null : Text(details.join(' · ')),
          onTap: () => widget.onSchedule(row),
          trailing: IconButton(
            tooltip: 'Schedule $title',
            onPressed: () => widget.onSchedule(row),
            icon: const Icon(Icons.add),
          ),
        );
        final drag = widget.dragItem;
        if (drag == null) return tile;
        return Draggable<CalendarItem>(
          data: drag(row),
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: Material(
            elevation: 2,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppLayout.panelMinWidth,
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.related),
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          child: tile,
        );
      },
    );
  }
}
