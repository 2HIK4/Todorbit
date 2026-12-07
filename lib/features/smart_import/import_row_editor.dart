import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_plan.dart';
import '../calendar/calendar_presentation.dart';
import '../shared/app_modal_shell.dart';
import '../shared/app_spacing.dart';
import '../shared/date_time_button_row.dart';
import '../shared/draft_interval.dart';
import '../shared/editor_title_field.dart';
import 'import_preview_support.dart';

typedef ImportRowEdit = ({ImportRow row, String? destination, bool remove});

Future<ImportRowEdit?> showImportRowEditor(
  BuildContext context, {
  required ImportPlan plan,
  required ImportRow row,
  required String heading,
  List<Category> categories = const [],
  List<Project> projects = const [],
  DateTime? anchor,
  int? estimate,
  int? index,
}) => showDialog<ImportRowEdit>(
  context: context,
  useRootNavigator: false,
  barrierDismissible: false,
  builder: (context) {
    final child = _ImportRowEditor(
      plan: plan,
      row: row,
      heading: heading,
      categories: categories,
      projects: projects,
      anchor: anchor,
      estimate: estimate,
      index: index,
    );
    return MediaQuery.sizeOf(context).width < AppLayout.breakpointCompact
        ? Dialog.fullscreen(child: child)
        : AppModalShell(maxWidth: AppLayout.dialogWideWidth, child: child);
  },
);

class _ImportRowEditor extends StatefulWidget {
  const _ImportRowEditor({
    required this.plan,
    required this.row,
    required this.heading,
    required this.categories,
    required this.projects,
    this.anchor,
    this.estimate,
    this.index,
  });
  final ImportPlan plan;
  final ImportRow row;
  final String heading;
  final List<Category> categories;
  final List<Project> projects;
  final DateTime? anchor;
  final int? estimate;
  final int? index;

  @override
  State<_ImportRowEditor> createState() => _ImportRowEditorState();
}

class _ImportRowEditorState extends State<_ImportRowEditor> {
  late final Map<String, Object?> values = Map.of(widget.row.fields);
  late final title = TextEditingController(text: values['title']?.toString());
  late final localId = TextEditingController(text: widget.row.id);
  late final notes = TextEditingController(text: values['notes']?.toString());
  late final location = TextEditingController(
    text: values['location']?.toString(),
  );
  late final estimateText = TextEditingController(
    text: values['estimateMinutes']?.toString(),
  );
  late final remaining = TextEditingController(
    text: values['remainingMinutes']?.toString(),
  );
  late final sourceId = TextEditingController(
    text: values['sourceId']?.toString(),
  );
  late DateTime? start = _instant('startsAt') ?? widget.anchor;
  late DateTime? end =
      _instant('endsAt') ??
      (start != null && (widget.estimate ?? 0) > 0
          ? start!.add(Duration(minutes: widget.estimate!))
          : null);
  late final String _initialSnapshot = _snapshot();
  String? error;
  bool endEdited = false;
  bool allowExit = false;

  String _snapshot() => jsonEncode({
    'title': title.text,
    'localId': localId.text,
    'notes': notes.text,
    'location': location.text,
    'estimate': estimateText.text,
    'remaining': remaining.text,
    'sourceId': sourceId.text,
    'start': start?.toUtc().toIso8601String(),
    'end': end?.toUtc().toIso8601String(),
    'destination': destination,
    'values': values,
  });

  bool get _isDirty => _snapshot() != _initialSnapshot;

  late String? destination = widget.plan.content.destinations[widget.row.id];
  @override
  void initState() {
    super.initState();
    // Ensure initial snapshot captures constructor-initialized defaults.
    _initialSnapshot;
  }

  ImportKind get kind => widget.row.kind;
  bool get timed => kind == ImportKind.event || kind == ImportKind.session;
  DateTime? _instant(String key) {
    final value = values[key];
    return value is String ? parseImportInstant(value)?.toLocal() : null;
  }

  @override
  void dispose() {
    for (final controller in [
      title,
      localId,
      notes,
      location,
      estimateText,
      remaining,
      sourceId,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _exit() async {
    if (!_isDirty) {
      _close();
      return;
    }
    final committed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved edits?'),
        content: const Text(
          'Your unsaved changes in this form will be lost if you close without saving.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard edits'),
          ),
        ],
      ),
    );
    if (committed == true && mounted) _close();
  }

  void _close([ImportRowEdit? result]) {
    setState(() => allowExit = true);
    Navigator.pop(context, result);
  }

  Future<DateTime?> _pickDay(DateTime? day) => showDatePicker(
    context: context,
    useRootNavigator: false,
    firstDate: DateTime(1),
    lastDate: DateTime(9999, 12, 31),
    initialDate: day ?? DateTime.now(),
  );

  Future<void> _pickInterval(bool first, {required bool time}) async {
    final current = (first ? start : end) ?? start ?? DateTime.now();
    DateTime? next;
    if (time) {
      final picked = await showTimePicker(
        context: context,
        useRootNavigator: false,
        initialTime: TimeOfDay.fromDateTime(current),
      );
      if (picked != null) {
        next = DateTime(
          current.year,
          current.month,
          current.day,
          picked.hour,
          picked.minute,
        );
      }
    } else {
      final picked = await _pickDay(current);
      if (picked != null) {
        next = DateTime(
          picked.year,
          picked.month,
          picked.day,
          current.hour,
          current.minute,
        );
      }
    }
    if (!mounted || next == null) return;
    setState(() {
      if (first) {
        if (!endEdited &&
            start != null &&
            end != null &&
            start!.isBefore(end!)) {
          end = endAfterMovingStart(start: start!, end: end!, nextStart: next!);
        }
        start = next;
      } else {
        endEdited = true;
        end = next;
      }
    });
  }

  Widget _date(String key, String label) {
    final raw = values[key];
    final day = raw is String ? parseImportDay(raw) : null;
    final date = day == null ? null : DateTime(day.year, day.month, day.day);
    return Row(
      children: [
        Expanded(
          child: DateTimeButtonRow(
            fieldLabel: label,
            dateLabel: date == null
                ? label
                : '$label · ${MaterialLocalizations.of(context).formatMediumDate(date)}',
            onDatePressed: () async {
              final next = await _pickDay(date);
              if (mounted && next != null) {
                setState(() => values[key] = localDate(next));
              }
            },
          ),
        ),
        if (raw != null)
          IconButton(
            tooltip: 'Clear $label',
            onPressed: () => setState(() => values.remove(key)),
            icon: const Icon(Icons.clear),
          ),
      ],
    );
  }

  Widget _interval(bool first) {
    final value = first ? start : end;
    final label = first ? 'Start' : 'End';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        DateTimeButtonRow(
          fieldLabel: label,
          dateLabel: value == null
              ? 'Choose date'
              : MaterialLocalizations.of(context).formatMediumDate(value),
          timeLabel: value == null
              ? 'Choose time'
              : calendarTimeLabel(context, value),
          onDatePressed: () => _pickInterval(first, time: false),
          onTimePressed: () => _pickInterval(first, time: true),
        ),
      ],
    );
  }

  Widget _choice(
    String label,
    String? selected,
    Map<String, String> options,
    ValueChanged<String?> change, {
    bool required = false,
  }) {
    final choices = {...options};
    if (selected != null && !choices.containsKey(selected)) {
      choices[selected] = 'Unavailable · $selected';
    }
    return DropdownButtonFormField<String>(
      key: ValueKey((label, selected)),
      initialValue: selected ?? '',
      decoration: InputDecoration(labelText: label),
      isExpanded: true,
      items: [
        DropdownMenuItem(value: '', child: Text(required ? 'Choose…' : 'None')),
        for (final entry in choices.entries)
          DropdownMenuItem(
            value: entry.key,
            child: Text(entry.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) => change(value == '' ? null : value),
    );
  }

  Map<String, String> _options(
    ImportKind type, {
    bool Function(ImportReviewRow)? where,
  }) => {
    for (final item in widget.plan.rows)
      if (item.kind == type &&
          item.id != widget.row.id &&
          item.included &&
          ImportValidator.idPattern.hasMatch(item.id) &&
          (where == null || where(item)))
        item.id: importRowLabel(item, widget.plan),
  };

  Widget _reference(
    String field,
    String label,
    Map<String, String> choices, {
    bool required = false,
  }) => _choice(
    label,
    values[field] is String ? values[field] as String : null,
    choices,
    (value) => setState(
      () => value == null ? values.remove(field) : values[field] = value,
    ),
    required: required,
  );

  Widget _number(TextEditingController controller, String label) => TextField(
    controller: controller,
    decoration: InputDecoration(labelText: label),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
  );

  void _textValue(
    String field,
    TextEditingController controller, {
    bool numeric = false,
  }) {
    if (controller.text.isEmpty) {
      values.remove(field);
    } else {
      values[field] = numeric
          ? int.tryParse(controller.text) ?? controller.text
          : controller.text;
    }
  }

  void _save() {
    final id = localId.text.trim();
    if (!ImportValidator.idPattern.hasMatch(id) ||
        (kind != ImportKind.session && title.text.trim().isEmpty) ||
        (timed && (start == null || end == null || !start!.isBefore(end!)))) {
      setState(
        () => error = 'Enter a valid identifier and required fields. A timed item needs an end after its start.',
      );
      return;
    }
    if (kind != ImportKind.session) values['title'] = title.text;
    if (kind == ImportKind.task || kind == ImportKind.event) {
      _textValue('notes', notes);
    }
    if (kind == ImportKind.event) _textValue('location', location);
    if (kind == ImportKind.task) {
      _textValue('estimateMinutes', estimateText, numeric: true);
      _textValue('remainingMinutes', remaining, numeric: true);
    }
    if ([
      ImportKind.task,
      ImportKind.event,
      ImportKind.session,
    ].contains(kind)) {
      _textValue('sourceId', sourceId);
    }
    if (timed) {
      values['startsAt'] = start!.toUtc().toIso8601String();
      values['endsAt'] = end!.toUtc().toIso8601String();
    }
    try {
      _close((
        row: ImportRow(kind, id, values),
        destination: destination,
        remove: false,
      ));
    } on FormatException {
      setState(
        () => error =
            'This item exceeds the draft limits. Shorten the affected values.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = ImportValidator.supportedFields[kind]!;
    final unsupported = values.keys
        .where((key) => !fields.contains(key))
        .toList();
    final dependencies = values['dependsOn'] is List
        ? (values['dependsOn'] as List).whereType<String>().toSet()
        : <String>{};
    final taskOptions = _options(ImportKind.task);
    final selectedTask = values['taskId'];
    final needsIdentifier = widget.plan.diagnostics.any(
      (issue) => issue.row == widget.index && issue.field == 'id',
    );
    Widget spacing(Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.related),
      child: child,
    );
    return PopScope<ImportRowEdit>(
      canPop: allowExit || !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(widget.heading),
          actions: [
            if (widget.index != null)
              IconButton(
                tooltip: kind == ImportKind.session
                    ? 'Remove work session'
                    : 'Remove from draft',
                onPressed: () => _close((
                  row: widget.row,
                  destination: destination,
                  remove: true,
                )),
                icon: const Icon(Icons.delete_outline),
              ),
            IconButton(
              tooltip: 'Close editor',
              onPressed: _exit,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(AppSpacing.content),
          children: [
            if (kind != ImportKind.session)
              spacing(
                EditorTitleField(
                  controller: title,
                  autofocus: widget.index == null,
                ),
              ),
            if (needsIdentifier)
              spacing(
                TextField(
                  controller: localId,
                  decoration: const InputDecoration(
                    labelText: 'Local identifier',
                  ),
                ),
              ),
            if (fields.contains('taskId'))
              spacing(
                _reference('taskId', 'Draft task', taskOptions, required: true),
              ),
            if (fields.contains('categoryId'))
              spacing(
                _reference(
                  'categoryId',
                  'Draft category',
                  _options(ImportKind.category),
                  required: kind == ImportKind.project,
                ),
              ),
            if (fields.contains('projectId'))
              spacing(
                _reference(
                  'projectId',
                  'Draft project',
                  _options(ImportKind.project),
                ),
              ),
            if (kind == ImportKind.category || kind == ImportKind.project)
              spacing(
                _choice(
                  'Use existing destination',
                  destination,
                  kind == ImportKind.category
                      ? {
                          for (final item in widget.categories)
                            item.id: item.name,
                        }
                      : {
                          for (final item in widget.projects)
                            item.id:
                                '${widget.categories.where((category) => category.id == item.categoryId).firstOrNull?.name ?? 'Category'} / ${item.name}',
                        },
                  (value) => setState(() => destination = value),
                ),
              ),
            if (kind == ImportKind.task) ...[
              spacing(
                _reference(
                  'parentId',
                  'Parent task',
                  _options(
                    ImportKind.task,
                    where: (item) => item.text('parentId') == null,
                  ),
                ),
              ),
              spacing(
                _choice(
                  'Status',
                  values['status']?.toString(),
                  {
                    for (final status in TaskStatus.values)
                      status.name: switch (status) {
                        TaskStatus.notStarted => 'Not started',
                        TaskStatus.inProgress => 'In progress',
                        TaskStatus.waiting => 'Waiting',
                        TaskStatus.onHold => 'On hold',
                        TaskStatus.completed => 'Completed',
                        TaskStatus.cancelled => 'Cancelled',
                      },
                  },
                  (value) => setState(
                    () => value == null
                        ? values.remove('status')
                        : values['status'] = value,
                  ),
                ),
              ),
              spacing(
                _choice(
                  'Priority',
                  values['priority']?.toString(),
                  const {'0': 'None', '1': 'Low', '2': 'Medium', '3': 'High'},
                  (value) => setState(
                    () => value == null
                        ? values.remove('priority')
                        : values['priority'] = int.parse(value),
                  ),
                ),
              ),
              spacing(_date('scheduledDay', 'Planned day')),
              spacing(_date('deadline', 'Deadline')),
              spacing(_number(estimateText, 'Estimate (minutes)')),
              spacing(_number(remaining, 'Remaining work (minutes)')),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lock scheduling'),
                value: values['schedulingLocked'] == true,
                onChanged: (value) =>
                    setState(() => values['schedulingLocked'] = value),
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Prerequisites (${dependencies.length})'),
                children: [
                  for (final entry in {
                    ...taskOptions,
                    for (final id in dependencies)
                      if (!taskOptions.containsKey(id)) id: 'Unavailable · $id',
                  }.entries)
                    CheckboxListTile(
                      value: dependencies.contains(entry.key),
                      title: Text(entry.value),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          dependencies.add(entry.key);
                        } else {
                          dependencies.remove(entry.key);
                        }
                        values['dependsOn'] = dependencies.toList();
                      }),
                    ),
                ],
              ),
            ],
            if (kind == ImportKind.checklistItem) ...[
              spacing(
                _reference(
                  'groupId',
                  'Checklist group',
                  _options(
                    ImportKind.checklist,
                    where: (item) => item.text('taskId') == selectedTask,
                  ),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Done'),
                value: values['done'] == true,
                onChanged: (value) =>
                    setState(() => values['done'] = value == true),
              ),
            ],
            if (timed) ...[
              spacing(_interval(true)),
              spacing(_interval(false)),
              if (widget.estimate != null &&
                  !endEdited &&
                  widget.anchor != null)
                spacing(
                  Text(
                    'End initially uses the ${widget.estimate}-minute estimate.',
                  ),
                ),
            ],
            if (kind == ImportKind.event)
              spacing(
                TextField(
                  controller: location,
                  decoration: const InputDecoration(labelText: 'Location'),
                ),
              ),
            if (fields.contains('notes'))
              spacing(
                TextField(
                  controller: notes,
                  minLines: 2,
                  maxLines: 6,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
              ),
            if (fields.contains('sourceId'))
              spacing(
                TextField(
                  controller: sourceId,
                  decoration: const InputDecoration(
                    labelText: 'Source identifier',
                  ),
                ),
              ),
            for (final field in unsupported)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Unsupported field · $field'),
                trailing: TextButton(
                  onPressed: () => setState(() => values.remove(field)),
                  child: const Text('Remove'),
                ),
              ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.content),
            child: FilledButton(
              onPressed: _save,
              child: const Text('Save to draft'),
            ),
          ),
        ),
      ),
    );
  }
}
