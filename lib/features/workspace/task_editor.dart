import 'planned_session_delete.dart';
import '../../data/alarm_device_store.dart';
import '../shared/app_motion.dart';
import '../../domain/task_composition.dart';
import 'checklist_groups_section.dart';
import '../shared/scroll_edge_fade.dart';
import '../../domain/task_resources.dart';
import 'unified_resources_section.dart';
import '../shared/settings_section.dart';

import 'package:life_manager/features/shared/anchored_select_field.dart';

import 'dart:math' as math;
import 'dart:convert';
import 'dart:io';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_controller.dart';
import '../../domain/models.dart';
import '../../domain/notifications.dart';
import '../../domain/alarms.dart';
import '../../domain/alarm_plan.dart';
import '../shared/alarm_field.dart';
import '../../platform/android/android_platform.dart';
import '../widget/native_widget_service.dart';
import 'task_notification_field.dart';
import '../../domain/task_view_preferences.dart';
import '../shared/icon_picker.dart';
import '../shared/checklist_entry.dart';
import '../shared/inline_spelling_controller.dart';
import '../../domain/recurrence.dart';
import '../scheduling/session_editor.dart';
import '../shared/app_section_heading.dart';
import '../shared/app_spacing.dart';
import '../shared/task_date_label.dart';
import '../shared/unsaved_editor_guard.dart';
import '../time_tracking/time_tracking_dialog.dart';
import '../templates/templates_dialog.dart';
import 'series_editor.dart';
import 'task_composition_section.dart';
import 'checklist_item_dialog.dart';
import 'composition_text.dart';
import 'progressive_plan_dialog.dart';

class _DraftSubtask {
  _DraftSubtask(this.title, {this.plannedDay, this.deadline});
  String title;
  DateTime? plannedDay;
  DateTime? deadline;
}

typedef TaskEditorController = EditorNavigationController;

class TaskEditor extends ConsumerStatefulWidget {
  const TaskEditor({
    super.key,
    this.task,
    this.parentTaskId,
    this.initialScheduled,
    this.onSaved,
    this.onCancel,
    this.protectUnsavedEdits = false,
    this.navigationController,
  });
  final LifeTask? task;
  final String? parentTaskId;
  final DateTime? initialScheduled;
  final VoidCallback? onSaved;
  final VoidCallback? onCancel;
  final bool protectUnsavedEdits;
  final TaskEditorController? navigationController;

  /// Computes any unfinished prerequisite tasks that are scheduled on or after
  /// the target scheduled date (or unscheduled), creating an ordering conflict.
  static List<LifeTask> findPrerequisiteConflicts({
    required LifeTask currentTask,
    required String targetScheduledDate,
    required List<TaskDependency> dependencies,
    required List<LifeTask> allTasks,
  }) {
    final byId = {for (final task in allTasks) task.id: task};
    return dependencies
        .where((link) => link.taskId == currentTask.id)
        .map((link) => byId[link.prerequisiteId])
        .whereType<LifeTask>()
        .where(
          (task) =>
              task.status != TaskStatus.completed &&
              (task.scheduledDate == null ||
                  targetScheduledDate.compareTo(task.scheduledDate!) <= 0),
        )
        .toList();
  }

  @override
  ConsumerState<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends ConsumerState<TaskEditor> {
  late final InlineSpellingController title;
  late final InlineSpellingController notes;
  late final TextEditingController plannedDuration;
  late final TextEditingController remainingWork;
  late final TextEditingController recurrenceInterval;
  late final TextEditingController recurrenceCount;
  late final TextEditingController progressiveSteps;
  late final InlineSpellingController checklistEntry;
  final List<String> draftChecklist = [];
  List<DraftTaskResource> draftResources = [];
  List<DraftChecklistGroup> draftChecklistGroups = [];
  final List<_DraftSubtask> draftSubtasks = [];
  final ScrollController editorScroll = ScrollController();
  late TaskStatus status;
  late int priority;
  String? categoryId;
  String? projectId;
  int organizationPickerRevision = 0;
  DateTime? scheduled;
  DateTime? deadline;
  DateTime? recurrenceEnd;
  RecurrenceKind? recurrenceKind;
  Set<int> recurrenceWeekdays = {};
  bool repeatPlanAtEnd = false;
  TaskNotification notification = const TaskNotification();
  AlarmConfig alarm = const AlarmConfig();
  AlarmConfig initialAlarm = const AlarmConfig();
  AlarmRule? initialAlarmRule;
  AlarmRule? initialFamilyAlarmRule;
  bool alarmForFamily = false;
  bool saving = false;
  bool schedulingLocked = false;
  String? iconKey;
  LifeTask? currentTask;
  late Set<String> prerequisiteIds;
  bool savingPrerequisites = false;
  late String initialDraft;
  late String initialPrerequisites;
  bool leaving = false;
  bool confirmingClose = false;
  String? titleError;

  void _onTitleChanged() {
    if (titleError != null && title.text.trim().isNotEmpty) {
      setState(() => titleError = null);
    }
  }

  String get draftKey => jsonEncode([
    title.text,
    notes.text,
    plannedDuration.text,
    remainingWork.text,
    recurrenceInterval.text,
    recurrenceCount.text,
    progressiveSteps.text,
    checklistEntry.text,
    status.name,
    priority,
    categoryId,
    projectId,
    scheduled?.toIso8601String(),
    deadline?.toIso8601String(),
    recurrenceEnd?.toIso8601String(),
    recurrenceKind?.name,
    recurrenceWeekdays.toList()..sort(),
    repeatPlanAtEnd,
    notification.toJson(),
    alarm.toJson(),
    alarmForFamily,
    schedulingLocked,
    iconKey,
    draftChecklist,
    [
      for (final group in draftChecklistGroups) [group.title, group.items],
    ],
    [
      for (final resource in draftResources)
        [resource.kind.name, resource.target, resource.label],
    ],
    [
      for (final t in draftSubtasks)
        [
          t.title,
          t.plannedDay?.toIso8601String(),
          t.deadline?.toIso8601String(),
        ],
    ],
  ]);

  String get prerequisiteKey => jsonEncode(prerequisiteIds.toList()..sort());

  bool get canLeave =>
      !widget.protectUnsavedEdits ||
      leaving ||
      draftKey == initialDraft && prerequisiteKey == initialPrerequisites;

  void fieldChanged() {
    if (widget.protectUnsavedEdits && mounted) setState(() {});
  }

  void finish() {
    if (!widget.protectUnsavedEdits) {
      widget.onSaved?.call();
      return;
    }
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onSaved?.call();
    });
  }

  Future<bool> confirmLeave() async {
    if (saving || savingPrerequisites || confirmingClose) return false;
    if (!canLeave) {
      confirmingClose = true;
      try {
        final decision = await askUnsavedEditorDecision(
          context,
          canSave: true,
          message: 'Your changes to this task have not been saved.',
        );
        if (!mounted) return false;
        return switch (decision) {
          UnsavedEditorDecision.discard => true,
          UnsavedEditorDecision.save => await _save(close: false),
          null => false,
        };
      } finally {
        confirmingClose = false;
      }
    }
    return mounted;
  }

  Future<void> cancel() async {
    if (!await confirmLeave()) return;
    if (!widget.protectUnsavedEdits) {
      widget.onCancel?.call();
      return;
    }
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onCancel?.call();
    });
  }

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    currentTask = task;
    notification = task?.notification ?? const TaskNotification();
    alarm = task == null
        ? const AlarmConfig()
        : taskAlarmRule(
                task,
                ref.read(appControllerProvider).alarmRules,
              )?.config ??
              const AlarmConfig();
    initialAlarm = alarm;
    if (task?.recurrenceSeriesId != null) {
      initialFamilyAlarmRule = ref
          .read(appControllerProvider)
          .alarmRules
          .where(
            (r) =>
                r.seriesId ==
                (task!.recurrenceFamilyId ?? task.recurrenceSeriesId),
          )
          .firstOrNull;
    }
    if (task != null) {
      initialAlarmRule = taskAlarmRule(
        task,
        ref.read(appControllerProvider).alarmRules,
      );
    }
    final workspace = ref.read(appControllerProvider);
    iconKey = task == null ? null : workspace.iconKeys['task:${task.id}'];
    prerequisiteIds = workspace.dependencies
        .where((link) => link.taskId == task?.id)
        .map((link) => link.prerequisiteId)
        .toSet();
    title = InlineSpellingController(
      text: task?.title ?? '',
      enabled: workspace.taskViewPreferences.spellCheckEnabled,
    );
    title.addListener(_onTitleChanged);
    notes = InlineSpellingController(
      text: task?.notes ?? '',
      enabled: workspace.taskViewPreferences.spellCheckEnabled,
    );
    plannedDuration = TextEditingController(
      text: task?.plannedDurationMinutes?.toString() ?? '',
    );
    remainingWork = TextEditingController(
      text: task?.remainingWorkMinutes?.toString() ?? '',
    );
    recurrenceInterval = TextEditingController(text: '1');
    recurrenceCount = TextEditingController();
    progressiveSteps = TextEditingController();
    checklistEntry = InlineSpellingController(
      enabled: workspace.taskViewPreferences.spellCheckEnabled,
    );
    schedulingLocked = task?.schedulingLocked ?? false;
    status = task?.status ?? TaskStatus.notStarted;
    priority = task?.priority ?? 0;
    categoryId = task?.categoryId;
    projectId = task?.projectId;
    if (task == null && widget.parentTaskId != null) {
      final parent = workspace.tasks
          .where((item) => item.id == widget.parentTaskId)
          .firstOrNull;
      categoryId = parent?.categoryId;
      projectId = parent?.projectId;
    }
    if (task == null && workspace.view == WorkspaceView.category) {
      categoryId = workspace.scopeId;
    } else if (task == null && workspace.view == WorkspaceView.project) {
      projectId = workspace.scopeId;
      for (final project in workspace.projects) {
        if (project.id == projectId) categoryId = project.categoryId;
      }
    }
    scheduled = task != null
        ? (task.scheduledDate == null
              ? null
              : DateTime.parse(task.scheduledDate!))
        : widget.initialScheduled ??
              (workspace.view != WorkspaceView.anytime &&
                      workspace.taskViewPreferences.newTaskPlannedDay ==
                          NewTaskPlannedDay.today
                  ? DateTime.now()
                  : null);
    deadline = task?.deadlineDate == null
        ? null
        : DateTime.parse(task!.deadlineDate!);
    initialDraft = draftKey;
    initialPrerequisites = prerequisiteKey;
    widget.navigationController?.attach(confirmLeave);
    for (final field in [
      title,
      notes,
      plannedDuration,
      remainingWork,
      recurrenceInterval,
      recurrenceCount,
      progressiveSteps,
      checklistEntry,
    ]) {
      field.addListener(fieldChanged);
    }
  }

  @override
  void didUpdateWidget(covariant TaskEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.navigationController != widget.navigationController) {
      oldWidget.navigationController?.detach(confirmLeave);
      widget.navigationController?.attach(confirmLeave);
    }
  }

  @override
  void dispose() {
    if (Platform.isAndroid) {
      for (final resource in draftResources.where(
        (r) => r.kind == TaskResourceKind.managed,
      )) {
        unawaited(
          AndroidPlatform.releaseImportedDocument(File(resource.target))
              .catchError((Object _) {}),
        );
      }
    }
    widget.navigationController?.detach(confirmLeave);
    title.removeListener(_onTitleChanged);
    title.dispose();
    notes.dispose();
    plannedDuration.dispose();
    remainingWork.dispose();
    recurrenceInterval.dispose();
    recurrenceCount.dispose();
    progressiveSteps.dispose();
    checklistEntry.dispose();
    editorScroll.dispose();
    super.dispose();
  }

  Future<String?> _newOrganizationName(String kind) async {
    var name = '';
    return showDialog<String>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (dialogContext) => AlertDialog(
        title: Text('New $kind'),
        content: TextField(
          autofocus: true,
          maxLength: 80,
          decoration: InputDecoration(labelText: '$kind name'),
          onChanged: (value) => name = value,
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) {
              Navigator.pop(dialogContext, value.trim());
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (name.trim().isNotEmpty) {
                Navigator.pop(dialogContext, name.trim());
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  Future<void> _createCategory() async {
    final name = await _newOrganizationName('category');
    if (name == null || !mounted) {
      if (mounted) setState(() => organizationPickerRevision++);
      return;
    }
    try {
      final controller = ref.read(appControllerProvider);
      await controller.addCategory(name);
      if (mounted) {
        setState(() {
          categoryId = controller.categories
              .where((item) => item.name == name)
              .last
              .id;
          projectId = null;
          organizationPickerRevision++;
        });
      }
    } catch (error) {
      if (mounted) setState(() => organizationPickerRevision++);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  Future<void> _createProject() async {
    final parentId = categoryId;
    if (parentId == null) return;
    final name = await _newOrganizationName('project');
    if (name == null || !mounted) {
      if (mounted) setState(() => organizationPickerRevision++);
      return;
    }
    try {
      final controller = ref.read(appControllerProvider);
      await controller.addProject(parentId, name);
      if (mounted) {
        setState(() {
          projectId = controller.projects
              .where((item) => item.categoryId == parentId && item.name == name)
              .last
              .id;
          organizationPickerRevision++;
        });
      }
    } catch (error) {
      if (mounted) setState(() => organizationPickerRevision++);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  void _addDraftChecklist() {
    final value = checklistEntry.text.trim();
    if (value.isEmpty) return;
    setState(() {
      draftChecklist.add(value);
      checklistEntry.clear();
    });
  }

  Future<void> _editDraftChecklist(int index) async {
    final result = await editChecklistItem(
      context,
      title: 'Edit checklist item',
      initialValue: draftChecklist[index],
      spellCheckEnabled: ref
          .read(appControllerProvider)
          .taskViewPreferences
          .spellCheckEnabled,
    );
    if (result != null && result.isNotEmpty && mounted) {
      setState(() => draftChecklist[index] = result);
    }
  }

  Future<void> _editDraftSubtask([int? index]) async {
    final previous = index == null ? null : draftSubtasks[index];
    final field = InlineSpellingController(
      text: previous?.title ?? '',
      enabled: ref
          .read(appControllerProvider)
          .taskViewPreferences
          .spellCheckEnabled,
    );
    ModalRoute<dynamic>? dialogRoute;
    DateTime? plannedDay = previous?.plannedDay;
    DateTime? childDeadline = previous?.deadline;
    final guard = GlobalKey<UnsavedEditorGuardState>();
    _DraftSubtask? accepted;
    String? titleError;
    final result = await showDialog<_DraftSubtask>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (dialogContext) {
        dialogRoute ??= ModalRoute.of(dialogContext);
        return StatefulBuilder(
          builder: (dialogContext, update) => UnsavedEditorGuard(
            key: guard,
            enabled: true,
            dirty:
                field.text != (previous?.title ?? '') ||
                plannedDay != previous?.plannedDay ||
                childDeadline != previous?.deadline,
            busy: false,
            onClose: () => Navigator.pop(dialogContext, accepted),
            child: AlertDialog(
              scrollable: true,
              title: Text(index == null ? 'Add subtask' : 'Edit subtask'),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      key: const ValueKey('draft-subtask-title'),
                      controller: field,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: 'Title',
                        errorText: titleError,
                      ),
                      onChanged: (_) => update(() => titleError = null),
                    ),
                    for (final isDeadline in [false, true])
                      ListTile(
                        title: Text(isDeadline ? 'Deadline' : 'Planned day'),
                        subtitle: Text(
                          (isDeadline ? childDeadline : plannedDay) == null
                              ? 'No date'
                              : localDate(
                                  (isDeadline ? childDeadline : plannedDay)!,
                                ),
                        ),
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate:
                                (isDeadline ? childDeadline : plannedDay) ??
                                DateTime.now(),
                            firstDate: DateTime(1900),
                            lastDate: DateTime(2100),
                          );
                          if (picked != null) {
                            update(() {
                              if (isDeadline) {
                                childDeadline = picked;
                              } else {
                                plannedDay = picked;
                              }
                            });
                          }
                        },
                        trailing:
                            (isDeadline ? childDeadline : plannedDay) == null
                            ? null
                            : IconButton(
                                tooltip:
                                    'Clear ${isDeadline ? 'deadline' : 'planned day'}',
                                icon: const Icon(Icons.close),
                                onPressed: () => update(() {
                                  if (isDeadline) {
                                    childDeadline = null;
                                  } else {
                                    plannedDay = null;
                                  }
                                }),
                              ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => guard.currentState?.close(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final cleaned = field.text.trim();
                    if (cleaned.isNotEmpty) {
                      accepted = _DraftSubtask(
                        cleaned,
                        plannedDay: plannedDay,
                        deadline: childDeadline,
                      );
                      guard.currentState?.close(saved: true);
                    } else {
                      update(() => titleError = 'Enter a subtask title.');
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        );
      },
    );
    // The dialog remains mounted through its exit animation after showDialog returns.
    await dialogRoute?.completed;
    field.dispose();
    if (result != null && mounted) {
      setState(() {
        if (index == null) {
          draftSubtasks.add(result);
        } else {
          draftSubtasks[index] = result;
        }
      });
    }
  }

  Widget _draftCompositionSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Checklist', style: Theme.of(context).textTheme.titleSmall),
      for (var index = 0; index < draftChecklist.length; index++)
        ListTile(
          dense: true,
          title: CompositionText(
            text: draftChecklist[index],
            display: ref
                .watch(appControllerProvider)
                .taskViewPreferences
                .compositionTextDisplay,
          ),
          trailing: PopupMenuButton<String>(
            tooltip: 'Draft checklist actions',
            onSelected: (action) {
              if (action == 'edit') {
                _editDraftChecklist(index);
              } else if (action == 'remove') {
                setState(() => draftChecklist.removeAt(index));
              } else if (action == 'up' || action == 'down') {
                setState(() {
                  final item = draftChecklist.removeAt(index);
                  draftChecklist.insert(
                    index + (action == 'up' ? -1 : 1),
                    item,
                  );
                });
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit')),
              if (index > 0)
                const PopupMenuItem(value: 'up', child: Text('Move up')),
              if (index < draftChecklist.length - 1)
                const PopupMenuItem(value: 'down', child: Text('Move down')),
              const PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ),
      ChecklistEntry(
        fieldKey: const ValueKey('draft-checklist-entry'),
        controller: checklistEntry,
        onAdd: _addDraftChecklist,
        tooltip: 'Add draft checklist item',
      ),
      const SizedBox(height: 12),
      const Divider(),
      Row(
        children: [
          Expanded(
            child: Text(
              'Subtasks',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          TextButton.icon(
            onPressed: () => _editDraftSubtask(),
            icon: const Icon(Icons.add),
            label: const Text('Add subtask'),
          ),
        ],
      ),
      for (var index = 0; index < draftSubtasks.length; index++)
        ListTile(
          dense: true,
          title: CompositionText(
            text: draftSubtasks[index].title,
            display: ref
                .watch(appControllerProvider)
                .taskViewPreferences
                .compositionTextDisplay,
          ),
          subtitle: Text(
            [
              if (draftSubtasks[index].plannedDay != null)
                'Planned ${localDate(draftSubtasks[index].plannedDay!)}',
              if (draftSubtasks[index].deadline != null)
                'Deadline ${localDate(draftSubtasks[index].deadline!)}',
            ].join(' · '),
          ),
          trailing: PopupMenuButton<String>(
            tooltip: 'Draft subtask actions',
            onSelected: (action) {
              if (action == 'edit') _editDraftSubtask(index);
              if (action == 'remove') {
                setState(() => draftSubtasks.removeAt(index));
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'remove', child: Text('Remove')),
            ],
          ),
        ),
    ],
  );

  void adoptCommittedTask(LifeTask task) {
    if (mounted) setState(() => currentTask = task);
  }

  List<TaskDraft> get draftChildren => [
    for (final child in draftSubtasks)
      TaskDraft(
        title: child.title,
        categoryId: categoryId,
        projectId: projectId,
        scheduledDate: child.plannedDay == null
            ? null
            : localDate(child.plannedDay!),
        deadlineDate: child.deadline == null
            ? null
            : localDate(child.deadline!),
      ),
  ];

  Future<void> _validateAlarmsAndNotifications(
    AppController controller, {
    required bool notificationChanged,
  }) async {
    AlarmConfig.fromJson(alarm.toJson());
    if (!alarm.sameAs(initialAlarm) && alarm.enabled) {
      if (alarm.mode == 'custom' &&
          !alarm.at!.isAfter(DateTime.now().toUtc())) {
        throw const FormatException('Choose a future alarm time.');
      }
      if (Platform.isAndroid &&
          await AlarmDeviceStore.active().enabled() &&
          !await AndroidPlatform.requestNotifications()) {
        throw StateError(
          'Allow notifications or remove the alarm before saving.',
        );
      }
      if (Platform.isWindows && await AlarmDeviceStore.active().enabled()) {
        if (!NativeWidgetService().isAvailable) {
          throw StateError('Alarms require the packaged Windows companion.');
        }
        await NativeWidgetService().ensureRemindersRunning();
      }
    }
    TaskNotification.fromJson(notification.toJson());
    if (notificationChanged &&
        notification.enabled &&
        !Platform.isAndroid &&
        !NativeWidgetService().isAvailable) {
      throw StateError(
        'The Windows companion is required for task notifications.',
      );
    }
    if (notificationChanged && notification.enabled && Platform.isAndroid) {
      if (!await AndroidPlatform.requestNotifications()) {
        throw StateError(
          'Notifications are not allowed. Allow them in Android Settings or turn this reminder off.',
        );
      }
    }
    if (notificationChanged &&
        notification.mode == 'custom' &&
        !notification.at!.isAfter(DateTime.now().toUtc())) {
      throw const FormatException('Choose a future notification time.');
    }
    if (notificationChanged &&
        notification.mode == 'session' &&
        !controller.sessions.any(
          (s) =>
              s.taskId == currentTask?.id &&
              s.outcome == SessionOutcome.upcoming &&
              s.endsAt.isAfter(DateTime.now().toUtc()),
        )) {
      throw const FormatException(
        'Add an upcoming work session or choose a custom notification time.',
      );
    }
  }

  TaskDraft _buildTaskDraft({
    required int? plannedMinutes,
    required int? remainingMinutes,
  }) {
    return TaskDraft(
      notification: notification,
      alarm: alarm.sameAs(initialAlarm) && !alarmForFamily ? null : alarm,
      alarmForFamily: alarmForFamily,
      alarmFamilyReviewRevision: initialFamilyAlarmRule?.updatedAt ?? 'new',
      alarmReviewRevision:
          initialAlarmRule?.taskId == currentTask?.id &&
              initialAlarmRule != null
          ? initialAlarmRule!.updatedAt
          : 'new',
      title: title.text,
      notes: notes.text,
      status: status,
      priority: priority,
      categoryId: categoryId,
      projectId: projectId,
      scheduledDate: scheduled == null ? null : localDate(scheduled!),
      deadlineDate: deadline == null ? null : localDate(deadline!),
      plannedDurationMinutes: plannedMinutes,
      remainingWorkMinutes: remainingMinutes,
      schedulingLocked: schedulingLocked,
    );
  }

  Future<bool> _confirmPrerequisiteConflicts(List<LifeTask> conflicts) async {
    final proceed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (context) => AlertDialog(
        title: const Text('Plan before prerequisites?'),
        content: Text(
          'This day is before unfinished prerequisite work: '
          '${conflicts.map((task) => task.title).join(', ')}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save anyway'),
          ),
        ],
      ),
    );
    return proceed == true;
  }

  Future<void> _persistTaskDraft({
    required AppController controller,
    required TaskDraft draft,
    required Set<String> reviewedPrerequisiteIds,
  }) async {
    if (currentTask == null) {
      if (widget.parentTaskId != null) {
        final parent = controller.tasks
            .where((task) => task.id == widget.parentTaskId)
            .firstOrNull;
        if (parent == null) throw StateError('Parent task is unavailable');
        await controller.addSubtask(
          parent,
          draft,
          resources: draftResources,
          onCommitted: adoptCommittedTask,
          groups: draftChecklistGroups,
        );
      } else if (recurrenceKind == null) {
        await controller.addTaskWithComposition(
          draft,
          [
            ...draftChecklist,
            if (checklistEntry.text.trim().isNotEmpty)
              checklistEntry.text.trim(),
          ],
          [
            for (final child in draftSubtasks)
              TaskDraft(
                title: child.title,
                categoryId: categoryId,
                projectId: projectId,
                scheduledDate: child.plannedDay == null
                    ? null
                    : localDate(child.plannedDay!),
                deadlineDate: child.deadline == null
                    ? null
                    : localDate(child.deadline!),
              ),
          ],
          resources: draftResources,
          onCommitted: adoptCommittedTask,
          groups: draftChecklistGroups,
        );
      } else {
        if (draft.scheduledDate == null) {
          throw const FormatException('Select a scheduled day for recurrence');
        }
        final interval = int.tryParse(recurrenceInterval.text.trim());
        final countText = recurrenceCount.text.trim();
        final count = countText.isEmpty ? null : int.tryParse(countText);
        if (interval == null ||
            interval < 1 ||
            (countText.isNotEmpty && (count == null || count < 1))) {
          throw const FormatException('Enter positive recurrence numbers');
        }
        await controller.addRecurringTask(
          draft,
          RecurrenceRule(
            kind: recurrenceKind!,
            startDate: draft.scheduledDate!,
            interval: interval,
            weekdays: recurrenceKind == RecurrenceKind.weekdays
                ? recurrenceWeekdays
                : const {},
            endDate: recurrenceEnd == null ? null : localDate(recurrenceEnd!),
            maxOccurrences: count,
          ),
          progressiveSteps: progressiveSteps.text.trim().isEmpty
              ? const []
              : progressiveSteps.text
                    .split('\n')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList(),
          repeatPlanAtEnd: repeatPlanAtEnd,
          checklist: [
            ...draftChecklist,
            if (checklistEntry.text.trim().isNotEmpty)
              checklistEntry.text.trim(),
          ],
          subtasks: draftChildren,
          resources: draftResources,
          onCommitted: adoptCommittedTask,
          groups: draftChecklistGroups,
        );
      }
    } else {
      await controller.updateTask(
        currentTask!,
        draft,
        reviewedPrerequisiteIds: reviewedPrerequisiteIds,
      );
    }
  }

  Future<void> _postSaveSyncAndReminders(
    AppController controller, {
    required bool notificationChanged,
  }) async {
    final saved =
        controller.tasks
            .where((task) => task.id == currentTask?.id)
            .firstOrNull ??
        currentTask ??
        controller.selectedTask;
    if (saved != null) currentTask = saved;
    if (saved != null) {
      final kind = widget.task == null && recurrenceKind != null
          ? 'series'
          : 'task';
      final id = kind == 'series'
          ? saved.recurrenceSeriesId ?? saved.id
          : saved.id;
      if (iconKey != controller.iconKeys['$kind:$id']) {
        await controller.setIcon(kind, id, iconKey);
      }
    }
    if (notificationChanged && notification.enabled && Platform.isWindows) {
      try {
        await NativeWidgetService().ensureRemindersRunning();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Task saved; reminder companion could not start: $e',
              ),
            ),
          );
        }
      }
    }
  }

  Future<bool> _save({bool close = true}) async {
    if (saving) return false;
    if (title.text.trim().isEmpty) {
      setState(() => titleError = 'Enter a task title.');
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter a task title.')));
      return false;
    }
    setState(() => saving = true);
    try {
      final controller = ref.read(appControllerProvider);
      final notificationChanged = !notification.sameAs(
        currentTask?.notification ?? const TaskNotification(),
      );
      await _validateAlarmsAndNotifications(
        controller,
        notificationChanged: notificationChanged,
      );
      final plannedMinutes = _parseMinutes(
        plannedDuration.text,
        'Planned minutes',
      );
      final remainingMinutes = _parseMinutes(
        remainingWork.text,
        'Remaining minutes',
        allowZero: true,
      );
      final draft = _buildTaskDraft(
        plannedMinutes: plannedMinutes,
        remainingMinutes: remainingMinutes,
      );
      final reviewedPrerequisiteIds = <String>{};
      if (currentTask != null &&
          draft.scheduledDate != currentTask!.scheduledDate &&
          draft.scheduledDate != null) {
        final conflicts = TaskEditor.findPrerequisiteConflicts(
          currentTask: currentTask!,
          targetScheduledDate: draft.scheduledDate!,
          dependencies: controller.dependencies,
          allTasks: controller.tasks,
        );
        if (conflicts.isNotEmpty) {
          if (!mounted) return false;
          final proceed = await _confirmPrerequisiteConflicts(conflicts);
          if (!proceed) return false;
          reviewedPrerequisiteIds.addAll(conflicts.map((task) => task.id));
        }
      }

      await _persistTaskDraft(
        controller: controller,
        draft: draft,
        reviewedPrerequisiteIds: reviewedPrerequisiteIds,
      );

      await _postSaveSyncAndReminders(
        controller,
        notificationChanged: notificationChanged,
      );
      if (mounted && close) finish();
      return mounted;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save task: $error')));
      }
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _newSubtask(LifeTask parent) async {
    await showDialog<void>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (dialogContext) => Dialog(
        child: SizedBox(
          width: math.min(520, MediaQuery.sizeOf(dialogContext).width - 48),
          height: math.min(620, MediaQuery.sizeOf(dialogContext).height - 64),
          child: TaskEditor(
            protectUnsavedEdits: true,
            parentTaskId: parent.id,
            onSaved: () => Navigator.pop(dialogContext),
            onCancel: () => Navigator.pop(dialogContext),
          ),
        ),
      ),
    );
  }

  int? _parseMinutes(String input, String label, {bool allowZero = false}) {
    final cleaned = input.trim();
    if (cleaned.isEmpty) return null;
    final value = int.tryParse(cleaned);
    if (value == null || value < (allowZero ? 0 : 1)) {
      throw FormatException(
        '$label must be ${allowZero ? 'zero or a positive' : 'a positive'} whole number',
      );
    }
    return value;
  }

  Future<void> _pickDate(bool isDeadline) async {
    final current = isDeadline ? deadline : scheduled;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        if (isDeadline) {
          deadline = picked;
        } else {
          scheduled = picked;
        }
      });
    }
  }

  Future<void> _pickRecurrenceEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: recurrenceEnd ?? scheduled ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => recurrenceEnd = picked);
  }

  Widget _planStep(LifeTask task) {
    final assignment = ref
        .watch(appControllerProvider)
        .progressiveAssignments[task.id];
    if (assignment == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        assignment.title == null
            ? 'Recurring plan finished. Add more activities or choose repeat.'
            : 'Current step: ${assignment.title}',
      ),
    );
  }

  Future<void> _skipOccurrence() async {
    final task = currentTask;
    if (task == null) return;
    final hasPlan = ref
        .read(appControllerProvider)
        .progressiveAssignments
        .containsKey(task.id);
    final carry = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (context) => AlertDialog(
        title: const Text('Skip this occurrence?'),
        content: Text(
          hasPlan
              ? 'This occurrence stays in history. Should the next scheduled occurrence repeat this activity?'
              : 'This occurrence will be kept in history as skipped. '
                    'For after-completion recurrence, no next day is calculated '
                    'without an actual completion.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Keep task'),
          ),
          if (hasPlan)
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Skip and continue plan'),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(hasPlan ? 'Skip and carry step' : 'Skip occurrence'),
          ),
        ],
      ),
    );
    if (carry == null) return;
    try {
      await ref
          .read(appControllerProvider)
          .skipRecurringOccurrence(task, carryPlan: hasPlan ? carry : null);
      if (mounted) finish();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not skip occurrence: $error')),
        );
      }
    }
  }

  Future<void> _resumeCompletionSeries() async {
    final skipped = currentTask;
    if (skipped == null) return;
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Planned day for the next occurrence',
    );
    if (picked == null) return;
    try {
      await ref
          .read(appControllerProvider)
          .resumeCompletionSeries(skipped, localDate(picked));
      if (mounted) finish();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not resume series: $error')),
        );
      }
    }
  }

  Future<void> _editSeries() async {
    final task = currentTask;
    if (task == null) return;
    final applied = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (context) =>
          SeriesEditorDialog(selected: task, beforeApply: confirmLeave),
    );
    if (applied == true && mounted) finish();
  }

  Future<void> _editSession([WorkSession? session]) async {
    final task = widget.task;
    if (task == null) return;
    await showDialog<void>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (context) => Dialog(
        child: SizedBox(
          width: math.min(460, MediaQuery.sizeOf(context).width - 48),
          height: math.min(550, MediaQuery.sizeOf(context).height - 64),
          child: SessionEditor(
            protectUnsavedEdits: true,
            session: session,
            initialTaskId: task.id,
            initialDay: scheduled ?? DateTime.now(),
            onClose: () => Navigator.pop(context),
          ),
        ),
      ),
    );
  }

  Future<void> _savePrerequisites() async {
    final task = currentTask;
    if (task == null) return;
    final submittedIds = {...prerequisiteIds};
    final submittedKey = prerequisiteKey;
    setState(() => savingPrerequisites = true);
    try {
      final controller = ref.read(appControllerProvider);
      await controller.setPrerequisites(task, submittedIds);
      currentTask = controller.tasks.firstWhere((item) => item.id == task.id);
      initialPrerequisites = submittedKey;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save prerequisites: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => savingPrerequisites = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final theme = Theme.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final field in [title, notes, checklistEntry]) {
        field.enabled = controller.taskViewPreferences.spellCheckEnabled;
      }
    });
    final projectChoices = controller.projects
        .where((project) => project.categoryId == categoryId)
        .toList();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (!saving) _save();
        },
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
          if (!saving) _save();
        },
        const SingleActivator(LogicalKeyboardKey.escape): cancel,
      },
      child: FocusScope(
        autofocus: true,
        child: PopScope(
          canPop: canLeave && !saving,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) cancel();
          },
          child: Padding(
            padding: AppLayout.pageInsets,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          widget.task == null ? 'New task' : 'Task details',
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close details',
                      constraints: const BoxConstraints(
                        minWidth: AppLayout.minTapTarget,
                        minHeight: AppLayout.minTapTarget,
                      ),
                      onPressed: cancel,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const Divider(height: AppSpacing.related),
                Expanded(
                  child: Scrollbar(
                    controller: editorScroll,
                    thumbVisibility: theme.platform != TargetPlatform.android,
                    child: FadingListView(
                      key: ValueKey(
                        'task-editor:${widget.task?.id ?? widget.parentTaskId ?? 'new'}',
                      ),
                      controller: editorScroll,
                      padding: AppSpacing.editorScrollPadding(
                        context,
                        bottom: AppSpacing.section,
                      ),
                      children: [
                        if (widget.parentTaskId != null) ...[
                          Text(
                            'Subtask of ${ref.watch(appControllerProvider).tasks.where((item) => item.id == widget.parentTaskId).map((item) => item.title).firstOrNull ?? 'task'}',
                          ),
                          const SizedBox(height: AppSpacing.gap),
                        ],
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const ValueKey('task-title-field'),
                                controller: title,
                                autofocus: widget.task == null,
                                minLines: 1,
                                maxLines: 3,
                                keyboardType: TextInputType.text,
                                textInputAction: TextInputAction.done,
                                inputFormatters: [
                                  FilteringTextInputFormatter
                                      .singleLineFormatter,
                                ],
                                decoration: InputDecoration(
                                  labelText: 'Title *',
                                  errorText: titleError,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.gap),
                            IconButton.outlined(
                              tooltip: 'Choose task icon',
                              constraints: const BoxConstraints(
                                minWidth: AppLayout.minTapTarget,
                                minHeight: AppLayout.minTapTarget,
                              ),
                              icon: Icon(
                                iconForKey(
                                  iconKey ??
                                      (widget.task?.recurrenceSeriesId == null
                                          ? null
                                          : controller
                                                .iconKeys['series:${widget.task!.recurrenceSeriesId}']),
                                  Icons.task_alt_outlined,
                                ),
                              ),
                              onPressed: () async {
                                final choice = await chooseBuiltInIcon(
                                  context,
                                  current: iconKey,
                                );
                                if (choice.$1 && mounted) {
                                  setState(() => iconKey = choice.$2);
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.related),
                        SettingsSection(
                          divider: true,
                          title: 'Notes',
                          initiallyExpanded: notes.text.isNotEmpty,
                          children: [
                            TextField(
                              key: const ValueKey('task-notes-field'),
                              controller: notes,
                              minLines: 2,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                labelText: 'Notes',
                              ),
                            ),
                          ],
                        ),
                        const AppSectionHeading('Schedule'),
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final planned = _dateRow(
                              'Scheduled day',
                              scheduled,
                              () => _pickDate(false),
                              () => setState(() => scheduled = null),
                            );
                            final due = _dateRow(
                              'Deadline',
                              deadline,
                              () => _pickDate(true),
                              () => setState(() => deadline = null),
                            );
                            final fieldWidth =
                                AppLayout.editorFieldMinWidth *
                                MediaQuery.textScalerOf(context).scale(14) /
                                14;
                            if (constraints.maxWidth <
                                fieldWidth * 2 + AppSpacing.related) {
                              return Column(children: [planned, due]);
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: planned),
                                const SizedBox(width: 12),
                                Expanded(child: due),
                              ],
                            );
                          },
                        ),
                        if (widget.task == null) ...[
                          const SizedBox(height: 12),
                          if (widget.parentTaskId == null)
                            AnchoredSelectField<RecurrenceKind?>(
                              initialValue: recurrenceKind,
                              decoration: const InputDecoration(
                                labelText: 'Repeat',
                              ),
                              items: const [
                                DropdownMenuItem<RecurrenceKind?>(
                                  value: null,
                                  child: Text('Does not repeat'),
                                ),
                                DropdownMenuItem(
                                  value: RecurrenceKind.daily,
                                  child: Text('Daily'),
                                ),
                                DropdownMenuItem(
                                  value: RecurrenceKind.weekly,
                                  child: Text('Weekly'),
                                ),
                                DropdownMenuItem(
                                  value: RecurrenceKind.weekdays,
                                  child: Text('Selected weekdays'),
                                ),
                                DropdownMenuItem(
                                  value: RecurrenceKind.monthly,
                                  child: Text('Monthly'),
                                ),
                                DropdownMenuItem(
                                  value: RecurrenceKind.yearly,
                                  child: Text('Yearly'),
                                ),
                                DropdownMenuItem(
                                  value: RecurrenceKind.afterCompletion,
                                  child: Text('After completion'),
                                ),
                              ],
                              onChanged: (value) => setState(() {
                                recurrenceKind = value;
                                if (value != null) {
                                  status = TaskStatus.notStarted;
                                }
                                if (value == RecurrenceKind.weekdays &&
                                    recurrenceWeekdays.isEmpty) {
                                  recurrenceWeekdays = {
                                    scheduled?.weekday ??
                                        DateTime.now().weekday,
                                  };
                                }
                              }),
                            ),
                          if (recurrenceKind != null) ...[
                            const SizedBox(height: 8),
                            TextField(
                              controller: recurrenceInterval,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText:
                                    recurrenceKind ==
                                        RecurrenceKind.afterCompletion
                                    ? 'Days after completion'
                                    : 'Repeat every (days, weeks, months, or years)',
                              ),
                            ),
                            if (recurrenceKind == RecurrenceKind.weekdays)
                              Wrap(
                                spacing: 4,
                                children: [
                                  for (var weekday = 1; weekday <= 7; weekday++)
                                    FilterChip(
                                      label: Text(
                                        const [
                                          'Mon',
                                          'Tue',
                                          'Wed',
                                          'Thu',
                                          'Fri',
                                          'Sat',
                                          'Sun',
                                        ][weekday - 1],
                                      ),
                                      selected: recurrenceWeekdays.contains(
                                        weekday,
                                      ),
                                      onSelected: (selected) => setState(() {
                                        if (selected) {
                                          recurrenceWeekdays.add(weekday);
                                        } else {
                                          recurrenceWeekdays.remove(weekday);
                                        }
                                      }),
                                    ),
                                ],
                              ),
                            const SizedBox(height: 8),
                            _dateRow(
                              'Repeat until',
                              recurrenceEnd,
                              _pickRecurrenceEnd,
                              () => setState(() => recurrenceEnd = null),
                            ),
                            TextField(
                              controller: recurrenceCount,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Stop after this many occurrences (optional)',
                              ),
                            ),
                            if (recurrenceKind !=
                                RecurrenceKind.afterCompletion) ...[
                              const SizedBox(height: 12),
                              TextField(
                                controller: progressiveSteps,
                                minLines: 2,
                                maxLines: 6,
                                decoration: const InputDecoration(
                                  labelText: 'Recurring task plan (optional)',
                                  hintText: 'One activity per line, in occurrence order',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Repeat plan after final step',
                                ),
                                value: repeatPlanAtEnd,
                                onChanged: (value) =>
                                    setState(() => repeatPlanAtEnd = value),
                              ),
                            ],
                          ],
                        ],
                        const SizedBox(height: 16),
                        SettingsSection(
                          divider: true,
                          title: 'Organization',
                          initiallyExpanded:
                              categoryId != null || projectId != null,
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final categoryField = AnchoredSelectField<String?>(
                                  key: ValueKey(
                                    'category:$categoryId:$organizationPickerRevision',
                                  ),
                                  initialValue: categoryId,
                                  decoration: const InputDecoration(
                                    labelText: 'Category',
                                  ),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text('None / Inbox'),
                                    ),
                                    ...controller.categories.map(
                                      (category) => DropdownMenuItem<String?>(
                                        value: category.id,
                                        child: Text(category.name),
                                      ),
                                    ),
                                    const DropdownMenuItem<String?>(
                                      value: '__new_category__',
                                      child: Text('+ New Category'),
                                    ),
                                  ],
                                  onChanged: (value) {
                                    if (value == '__new_category__') {
                                      _createCategory();
                                      return;
                                    }
                                    setState(() {
                                      categoryId = value;
                                      projectId = null;
                                    });
                                  },
                                );
                                final projectField = AnchoredSelectField<String?>(
                                  key: ValueKey(
                                    'project:$projectId:$categoryId:$organizationPickerRevision',
                                  ),
                                  initialValue: projectId,
                                  decoration: const InputDecoration(
                                    labelText: 'Project',
                                  ),
                                  items: [
                                    const DropdownMenuItem<String?>(
                                      value: null,
                                      child: Text('None'),
                                    ),
                                    ...projectChoices.map(
                                      (project) => DropdownMenuItem<String?>(
                                        value: project.id,
                                        child: Text(project.name),
                                      ),
                                    ),
                                    const DropdownMenuItem<String?>(
                                      value: '__new_project__',
                                      child: Text('+ New Project'),
                                    ),
                                  ],
                                  onChanged: categoryId == null
                                      ? null
                                      : (value) {
                                          if (value == '__new_project__') {
                                            _createProject();
                                          } else {
                                            setState(() => projectId = value);
                                          }
                                        },
                                );
                                if (constraints.maxWidth <
                                    380 *
                                        MediaQuery.textScalerOf(context)
                                            .scale(1)) {
                                  return Column(
                                    children: [
                                      categoryField,
                                      const SizedBox(height: 12),
                                      projectField,
                                    ],
                                  );
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: categoryField),
                                    const SizedBox(width: 12),
                                    Expanded(child: projectField),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                        if (widget.task?.recurrenceSeriesId != null) ...[
                          const SizedBox(height: 12),
                          SettingsSection(
                            divider: true,
                            title: 'Recurring occurrence',
                            description: widget.task!.nominalDate == null
                                ? 'Edits affect this occurrence'
                                : '${taskDateLabel(context, widget.task!.nominalDate!)} · Edits affect this occurrence',
                            initiallyExpanded: true,
                            children: [
                              if (widget.task!.recurrenceDisposition ==
                                      'skipped' ||
                                  widget.task!.recurrenceRescheduled) ...[
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (widget.task!.recurrenceDisposition ==
                                        'skipped')
                                      Chip(
                                        avatar: const Icon(
                                          Icons.skip_next,
                                          size: 16,
                                        ),
                                        label: const Text('Skipped'),
                                      ),
                                    if (widget.task!.recurrenceRescheduled)
                                      Chip(
                                        avatar: const Icon(
                                          Icons.edit_calendar,
                                          size: 16,
                                        ),
                                        label: const Text('Rescheduled'),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                              ],
                              if (widget.task!.recurrenceKindName !=
                                  RecurrenceKind.afterCompletion.name) ...[
                                _planStep(widget.task!),
                                const SizedBox(height: 12),
                              ],
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: _editSeries,
                                    icon: const Icon(Icons.repeat, size: 18),
                                    label: const Text('Edit series'),
                                  ),
                                  if (widget.task!.recurrenceKindName !=
                                      RecurrenceKind.afterCompletion.name)
                                    OutlinedButton.icon(
                                      onPressed: () => showDialog<void>(
                                        context: context,
                                        animationStyle: AppMotion.style(
                                          context,
                                        ),
                                        builder: (context) =>
                                            ProgressivePlanDialog(
                                              task: widget.task!,
                                            ),
                                      ),
                                      icon: const Icon(
                                        Icons.library_books_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('Edit plan'),
                                    ),
                                  if (widget.task!.recurrenceDisposition ==
                                          'skipped' &&
                                      widget.task!.recurrenceKindName ==
                                          'afterCompletion')
                                    OutlinedButton.icon(
                                      onPressed: _resumeCompletionSeries,
                                      icon: const Icon(
                                        Icons.restart_alt,
                                        size: 18,
                                      ),
                                      label: const Text('Resume series'),
                                    ),
                                  if (widget.task!.isOpen)
                                    OutlinedButton.icon(
                                      onPressed: _skipOccurrence,
                                      icon: const Icon(
                                        Icons.skip_next,
                                        size: 18,
                                      ),
                                      label: const Text('Skip occurrence'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: AppSpacing.related),
                        if (currentTask case final task?) ...[
                          SettingsSection(
                            divider: true,
                            title: 'Resources',
                            description: 'Files and links save immediately.',
                            children: [
                              UnifiedResourcesSection.persisted(
                                key: ValueKey('resources:${task.id}'),
                                taskId: task.id,
                                repository: controller.repository,
                                subtasks: controller.tasks
                                    .where(
                                      (t) =>
                                          controller.taskParents[t.id] ==
                                          task.id,
                                    )
                                    .toList(),
                                onAddSubtask:
                                    controller.taskParents.containsKey(task.id)
                                    ? null
                                    : (title) async {
                                        LifeTask? created;
                                        await controller.addSubtask(
                                          task,
                                          TaskDraft(title: title),
                                          onCommitted: (child) =>
                                              created = child,
                                        );
                                        controller.select(task.id);
                                        return created;
                                      },
                              ),
                            ],
                          ),
                          SettingsSection(
                            divider: true,
                            title: 'Checklist and subtasks',
                            description:
                                'Checklist and subtask edits save immediately.',
                            children: [
                              TaskCompositionSection(
                                task: task,
                                onAddSubtask:
                                    ref
                                        .watch(appControllerProvider)
                                        .taskParents
                                        .containsKey(task.id)
                                    ? null
                                    : () => _newSubtask(task),
                              ),
                            ],
                          ),
                        ],
                        if (currentTask == null)
                          SettingsSection(
                            divider: true,
                            title: 'Checklist and subtasks',
                            children: [
                              if (recurrenceKind != null)
                                const Text(
                                  'Checklists, subtasks and resources belong to the first occurrence.',
                                ),
                              DraftChecklistGroups(
                                groups: draftChecklistGroups,
                                onChanged: (value) => setState(
                                  () => draftChecklistGroups = value,
                                ),
                              ),
                              if (widget.parentTaskId == null)
                                _draftCompositionSection(),
                            ],
                          ),
                        if (currentTask == null)
                          SettingsSection(
                            divider: true,
                            title: 'Resources',
                            children: [
                              UnifiedResourcesSection.draft(
                                resources: draftResources,
                                onChanged: (value) {
                                  if (Platform.isAndroid) {
                                    for (final removed in draftResources.where(
                                      (r) =>
                                          r.kind == TaskResourceKind.managed &&
                                          !value.any(
                                            (next) => next.target == r.target,
                                          ),
                                    )) {
                                      unawaited(
                                        AndroidPlatform.releaseImportedDocument(
                                          File(removed.target),
                                        ).catchError((Object _) {}),
                                      );
                                    }
                                  }
                                  setState(() => draftResources = value);
                                },
                              ),
                            ],
                          ),
                        if (theme.platform != TargetPlatform.linux)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Column(
                              children: [
                                AlarmField(
                                  value: alarm,
                                  recurring:
                                      recurrenceKind != null ||
                                      currentTask?.recurrenceSeriesId != null,
                                  allowCustom: !alarmForFamily,
                                  onChanged: (value) => setState(() {
                                    alarm = value;
                                    if (value.enabled) {
                                      notification = const TaskNotification();
                                    }
                                  }),
                                ),
                                if (alarm.enabled &&
                                    alarm.mode == 'planned' &&
                                    scheduled == null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.info_outline,
                                          size: 16,
                                          color: theme.colorScheme.primary,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Waiting for a planned day. Choose a day above or use an exact alarm time.',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (alarm.enabled &&
                                    alarm.mode == 'relative' &&
                                    !ref
                                        .read(appControllerProvider)
                                        .sessions
                                        .any(
                                          (s) =>
                                              s.taskId == currentTask?.id &&
                                              s.outcome ==
                                                  SessionOutcome.upcoming &&
                                              s.startsAt.isAfter(
                                                DateTime.now(),
                                              ),
                                        ))
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Icon(
                                          Icons.info_outline,
                                          size: 16,
                                          color: theme.colorScheme.primary,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            'Waiting for an upcoming work session. An exact alarm time works without one.',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (currentTask?.recurrenceSeriesId != null &&
                                    alarm.enabled)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: CheckboxListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text('Use as series alarm'),
                                      subtitle: Text(
                                        "Updates the series rule and replaces this occurrence's override. Other occurrence overrides stay unchanged.",
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                      value: alarmForFamily,
                                      onChanged: (v) => setState(
                                        () => alarmForFamily = v ?? false,
                                      ),
                                    ),
                                  ),
                                if (notification.enabled && !alarm.enabled)
                                  TaskNotificationField(
                                    value: notification,
                                    onChanged: (value) =>
                                        setState(() => notification = value),
                                  ),
                              ],
                            ),
                          ),
                        SettingsSection(
                          divider: true,
                          initiallyExpanded:
                              status != TaskStatus.notStarted || priority != 0,
                          title: 'Status and priority',
                          description: widget.task == null
                              ? 'Optional for a new task'
                              : null,
                          children: [
                            AnchoredSelectField<TaskStatus>(
                              key: ValueKey('status:$status:$recurrenceKind'),
                              initialValue: status,
                              decoration: const InputDecoration(
                                labelText: 'Status',
                              ),
                              items: TaskStatus.values
                                  .map(
                                    (value) => DropdownMenuItem(
                                      value: value,
                                      child: Text(_statusName(value)),
                                    ),
                                  )
                                  .toList(),
                              onChanged:
                                  widget.task == null && recurrenceKind != null
                                  ? null
                                  : (value) => setState(() => status = value!),
                            ),
                            const SizedBox(height: AppSpacing.related),
                            AnchoredSelectField<int>(
                              initialValue: priority,
                              decoration: const InputDecoration(
                                labelText: 'Priority',
                              ),
                              items: const [
                                DropdownMenuItem(value: 0, child: Text('None')),
                                DropdownMenuItem(value: 1, child: Text('Low')),
                                DropdownMenuItem(
                                  value: 2,
                                  child: Text('Medium'),
                                ),
                                DropdownMenuItem(value: 3, child: Text('High')),
                              ],
                              onChanged: (value) =>
                                  setState(() => priority = value!),
                            ),
                          ],
                        ),
                        SettingsSection(
                          divider: true,
                          initiallyExpanded:
                              plannedDuration.text.isNotEmpty ||
                              remainingWork.text.isNotEmpty ||
                              schedulingLocked,
                          title: 'Estimates and schedule protection',
                          description: widget.task == null
                              ? 'Optional planning details'
                              : null,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: plannedDuration,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Planned minutes',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.gap),
                                Expanded(
                                  child: TextField(
                                    controller: remainingWork,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Remaining minutes',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Protect schedule'),
                              subtitle: const Text(
                                'Smart Reschedule will not move this task or its sessions.',
                              ),
                              value: schedulingLocked,
                              onChanged: (value) =>
                                  setState(() => schedulingLocked = value),
                            ),
                          ],
                        ),
                        if (widget.task != null) ...[
                          const SizedBox(height: 16),
                          OutlinedButton.icon(
                            onPressed: () {
                              final task = currentTask;
                              if (task == null) return;
                              showSaveTemplateDialog(
                                context,
                                sourceName: task.title,
                                save: (name) => ref
                                    .read(appControllerProvider)
                                    .saveTaskTemplate(task, name),
                              );
                            },
                            icon: const Icon(Icons.copy_all_outlined),
                            label: const Text('Save task or routine template'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () => showDialog<void>(
                              context: context,
                              animationStyle: AppMotion.style(context),
                              builder: (_) =>
                                  TimeTrackingDialog(taskId: widget.task!.id),
                            ),
                            icon: const Icon(Icons.timer_outlined),
                            label: const Text('Actual work and timer'),
                          ),
                          const SizedBox(height: 8),
                          SettingsSection(
                            divider: true,
                            title: 'Prerequisites',
                            description:
                                controller
                                    .unmetPrerequisites(widget.task!.id)
                                    .isEmpty
                                ? 'No unmet prerequisites'
                                : 'Blocked by ${controller.unmetPrerequisites(widget.task!.id).length} task(s)',
                            contentPadding: const EdgeInsets.fromLTRB(
                              8,
                              0,
                              8,
                              16,
                            ),
                            children: [
                              const Text(
                                'A task can appear in any project. Sequence order is separate.',
                              ),
                              for (final candidate in controller.tasks.where(
                                (item) => item.id != widget.task!.id,
                              ))
                                CheckboxListTile(
                                  dense: true,
                                  title: Text(candidate.title),
                                  subtitle: Text(
                                    candidate.status == TaskStatus.completed
                                        ? 'Completed'
                                        : 'Incomplete',
                                  ),
                                  value: prerequisiteIds.contains(candidate.id),
                                  onChanged: (value) => setState(() {
                                    if (value == true) {
                                      prerequisiteIds.add(candidate.id);
                                    } else {
                                      prerequisiteIds.remove(candidate.id);
                                    }
                                  }),
                                ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: OutlinedButton(
                                  onPressed: savingPrerequisites
                                      ? null
                                      : _savePrerequisites,
                                  child: const Text('Save prerequisites'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Planned work sessions',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Add work session',
                                onPressed: () => _editSession(),
                                icon: const Icon(Icons.add),
                              ),
                            ],
                          ),
                          for (final session in controller.sessions.where(
                            (item) => item.taskId == widget.task!.id,
                          ))
                            ListTile(
                              dense: true,
                              title: Text(
                                '${localDate(session.startsAt.toLocal())} · ${session.outcome.name}',
                              ),
                              subtitle: Text(
                                session.needsConfirmation
                                    ? 'Needs confirmation'
                                    : session.lateStart
                                    ? 'Late start'
                                    : 'Tap to edit',
                              ),
                              trailing:
                                  session.outcome == SessionOutcome.upcoming &&
                                      session.actualStartedAt == null
                                  ? PlannedSessionDelete(session: session)
                                  : null,
                              onTap: () => _editSession(session),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                const Divider(height: AppSpacing.related),
                Tooltip(
                  message: widget.task == null
                      ? 'Create task (Ctrl+S, Ctrl+Enter)'
                      : 'Save changes (Ctrl+S, Ctrl+Enter)',
                  child: FilledButton.icon(
                    onPressed: saving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(
                      saving
                          ? 'Saving…'
                          : widget.task == null
                          ? 'Create task'
                          : 'Save changes',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dateRow(
    String label,
    DateTime? date,
    VoidCallback pick,
    VoidCallback clear,
  ) {
    final formatted = date == null
        ? 'No date'
        : MaterialLocalizations.of(context).formatShortDate(date);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: date == null ? 'Set $label' : 'Change $label',
                  child: OutlinedButton.icon(
                    onPressed: pick,
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: Text(
                      formatted,
                      semanticsLabel: '$label, $formatted',
                    ),
                  ),
                ),
              ),
              if (date != null)
                IconButton(
                  tooltip: 'Clear $label',
                  constraints: const BoxConstraints(
                    minWidth: AppLayout.minTapTarget,
                    minHeight: AppLayout.minTapTarget,
                  ),
                  onPressed: clear,
                  icon: const Icon(Icons.close, size: 18),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _statusName(TaskStatus status) => switch (status) {
  TaskStatus.notStarted => 'Not started',
  TaskStatus.inProgress => 'In progress',
  TaskStatus.waiting => 'Waiting',
  TaskStatus.onHold => 'On hold',
  TaskStatus.completed => 'Completed',
  TaskStatus.cancelled => 'Cancelled',
};
