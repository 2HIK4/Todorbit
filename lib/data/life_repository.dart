import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' show max;

import 'package:meta/meta.dart';
import 'package:drift/drift.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:uuid/uuid.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../domain/models.dart';
import '../domain/recurrence.dart';
import '../domain/series_edit.dart';
import '../domain/habits.dart';
import '../domain/goals.dart';
import '../domain/time_tracking.dart';
import '../domain/templates.dart';
import '../domain/saved_views.dart';
import '../domain/trash.dart';
import '../domain/notifications.dart';
import '../domain/alarms.dart';
import '../domain/task_resources.dart';
import '../domain/task_composition.dart';
import '../domain/progressive_plan.dart';
import '../domain/scheduling_models.dart';
import '../domain/smart_import/import_document.dart';
import '../domain/smart_import/import_plan.dart';
import 'app_database.dart';
import 'support_introduction_store.dart';
import 'backup_service.dart';
import 'sync_schema.dart';
import 'profile_fingerprint.dart';
import 'sync_exchange_models.dart';
import 'cloud/cloud_storage_provider.dart';
import 'cloud/sync_batch_codec.dart';
import '../domain/sync/causal_record.dart';
import '../domain/sync/sync_visibility.dart';
import '../domain/sync/portable_record_merge.dart';
import '../domain/sync/portable_preferences.dart';

part 'series_edit_repository.dart';
part 'habit_repository.dart';
part 'goal_repository.dart';
part 'time_repository.dart';
part 'template_repository.dart';
part 'saved_view_repository.dart';
part 'trash_repository.dart';
part 'reports_repository.dart';
part 'notification_repository.dart';
part 'alarm_repository.dart';
part 'task_resource_repository.dart';
part 'event_repository.dart';
part 'entity_icon_repository.dart';
part 'task_composition_repository.dart';
part 'progressive_plan_repository.dart';
part 'sync_repository.dart';
part 'sync_exchange_repository.dart';
part 'sync_incoming_repository.dart';
part 'sync_lease_repository.dart';
part 'sync_apply_repository.dart';
part 'sync_resolution_repository.dart';
part 'sync_status_repository.dart';
part 'sync_restore_repository.dart';
part 'smart_import_repository.dart';

class LifeRepository {
  LifeRepository(this.db, {DateTime Function()? taskClock})
    : _taskClock = taskClock ?? DateTime.now;

  @visibleForTesting
  final AppDatabase db;
  final DateTime Function() _taskClock;
  final _uuid = const Uuid();

  Future<void> close() async {
    await db.close();
  }

  // updated_at is also the persisted task concurrency token. A frozen/coarse
  // clock or rollback must never reuse it. Writers with an expected snapshot use
  // this value in the same CAS; unconditional writers read it in their transaction.
  DateTime _nextTaskRevision(DateTime previous) {
    final wallTime = _taskClock().toUtc();
    return wallTime.isAfter(previous)
        ? wallTime
        : previous.toUtc().add(const Duration(microseconds: 1));
  }

  Future<DateTime> _nextStoredTaskRevision(String id) async {
    final row = await db
        .customSelect(
          'SELECT updated_at FROM tasks WHERE id=?',
          variables: [Variable.withString(id)],
        )
        .getSingle();
    return _nextTaskRevision(DateTime.parse(row.read<String>('updated_at')));
  }

  Future<bool> claimSupportIntroduction(File file) =>
      SupportIntroductionStore(file).claim();

  Future<List<Category>> categories() async {
    final rows = await db
        .customSelect(
          'SELECT * FROM categories WHERE deleted_at IS NULL ORDER BY name COLLATE NOCASE',
        )
        .get();
    return rows
        .map(
          (r) => Category(
            id: r.read<String>('id'),
            name: r.read<String>('name'),
            createdAt: DateTime.parse(r.read<String>('created_at')),
            eventColor: r.read<int?>('event_color'),
          ),
        )
        .toList();
  }

  Future<List<Project>> projects() async {
    final rows = await db.customSelect('''SELECT p.* FROM projects p
          JOIN categories c ON c.id=p.category_id
          WHERE p.deleted_at IS NULL AND c.deleted_at IS NULL
          ORDER BY p.name COLLATE NOCASE''').get();
    return rows
        .map(
          (r) => Project(
            id: r.read<String>('id'),
            categoryId: r.read<String>('category_id'),
            name: r.read<String>('name'),
            createdAt: DateTime.parse(r.read<String>('created_at')),
          ),
        )
        .toList();
  }

  Future<List<LifeTask>> tasks() => _tasksMatching();

  Future<List<LifeTask>> _tasksMatching({
    String where = '',
    List<Variable> variables = const [],
    int? limit,
  }) async {
    final rows = await db
        .customSelect(
          '''SELECT t.*, o.series_id AS recurrence_series_id,
              o.ordinal AS recurrence_ordinal, o.nominal_date,
              o.disposition AS recurrence_disposition,
              o.is_edited AS recurrence_edited,
              o.is_rescheduled AS recurrence_rescheduled,
              s.kind AS recurrence_kind, s.family_id AS recurrence_family_id
            FROM tasks t LEFT JOIN recurrence_occurrences o ON o.task_id=t.id
            LEFT JOIN recurrence_series s ON s.id=o.series_id
            LEFT JOIN categories c ON c.id=t.category_id
            LEFT JOIN projects p ON p.id=t.project_id
            LEFT JOIN task_parent_links link ON link.child_id=t.id
            LEFT JOIN tasks parent ON parent.id=link.parent_id
            WHERE t.deleted_at IS NULL AND t.archived_at IS NULL
              AND (s.id IS NULL OR (s.deleted_at IS NULL AND s.archived_at IS NULL))
              AND (c.id IS NULL OR c.deleted_at IS NULL)
              AND (p.id IS NULL OR p.deleted_at IS NULL)
              AND (link.parent_id IS NULL OR
                (parent.deleted_at IS NULL AND parent.archived_at IS NULL))
            $where
            ORDER BY t.priority DESC, t.scheduled_date ASC, t.created_at DESC
            ${limit == null ? '' : 'LIMIT ?'}''',
          variables: [...variables, if (limit != null) Variable.withInt(limit)],
        )
        .get();
    return rows.map(_taskFromRow).toList();
  }

  Future<List<TaskDependency>> dependencies() async {
    final rows = await db.customSelect(
      '''SELECT d.task_id, d.prerequisite_id FROM task_dependencies d
          JOIN tasks t ON t.id=d.task_id JOIN tasks p ON p.id=d.prerequisite_id
          WHERE t.deleted_at IS NULL AND t.archived_at IS NULL
            AND p.deleted_at IS NULL AND p.archived_at IS NULL
          ORDER BY d.task_id, d.prerequisite_id''',
    ).get();
    return rows
        .map(
          (row) => TaskDependency(
            taskId: row.read<String>('task_id'),
            prerequisiteId: row.read<String>('prerequisite_id'),
          ),
        )
        .toList();
  }

  /// Replaces one task's prerequisites atomically; a rejected cycle leaves the
  /// previous links intact.
  Future<void> setPrerequisites(
    LifeTask previous,
    Set<String> prerequisiteIds,
  ) async {
    final taskId = previous.id;
    if (prerequisiteIds.contains(taskId)) {
      throw ArgumentError('A task cannot depend on itself');
    }
    await db.transaction(() async {
      await _requireActiveTask(taskId);
      final existing = await db
          .customSelect(
            'SELECT updated_at FROM tasks WHERE id=?',
            variables: [Variable.withString(taskId)],
          )
          .getSingleOrNull();
      if (existing == null ||
          existing.read<String>('updated_at') != previous.revision) {
        throw StateError(
          'This task changed elsewhere. Reopen it before editing prerequisites.',
        );
      }
      await db.customUpdate(
        'DELETE FROM task_dependencies WHERE task_id=?',
        variables: [Variable.withString(taskId)],
      );
      final now = _nextTaskRevision(previous.updatedAt).toIso8601String();
      for (final prerequisiteId in prerequisiteIds) {
        final prerequisite = await db
            .customSelect(
              'SELECT id FROM tasks WHERE id=? AND deleted_at IS NULL AND archived_at IS NULL',
              variables: [Variable.withString(prerequisiteId)],
            )
            .getSingleOrNull();
        if (prerequisite == null) {
          throw ArgumentError('Prerequisite does not exist');
        }
        final cycle = await db
            .customSelect(
              '''
          WITH RECURSIVE ancestors(id) AS (
            SELECT prerequisite_id FROM task_dependencies WHERE task_id=?
            UNION
            SELECT d.prerequisite_id FROM task_dependencies d
            JOIN ancestors a ON d.task_id=a.id
          ) SELECT 1 FROM ancestors WHERE id=? LIMIT 1
        ''',
              variables: [
                Variable.withString(prerequisiteId),
                Variable.withString(taskId),
              ],
            )
            .getSingleOrNull();
        if (cycle != null) {
          throw ArgumentError('Dependency would create a cycle');
        }
        await _insertPrerequisite(taskId, prerequisiteId, now);
      }
      await db.customUpdate(
        'UPDATE tasks SET updated_at=? WHERE id=?',
        variables: [Variable.withString(now), Variable.withString(taskId)],
      );
    });
  }

  Future<void> _insertPrerequisite(
    String taskId,
    String prerequisiteId,
    String now,
  ) => db.customStatement(
    'INSERT INTO task_dependencies(task_id,prerequisite_id,created_at) VALUES(?,?,?)',
    [taskId, prerequisiteId, now],
  );

  Future<List<TaskSequence>> sequences() async {
    final rows = await db
        .customSelect(
          'SELECT * FROM task_sequences ORDER BY name COLLATE NOCASE, id',
        )
        .get();
    final memberships = await db
        .customSelect(
          'SELECT sequence_id,task_id FROM sequence_tasks ORDER BY sequence_id,position',
        )
        .get();
    final taskIdsBySequence = <String, List<String>>{};
    for (final row in memberships) {
      taskIdsBySequence
          .putIfAbsent(row.read<String>('sequence_id'), () => [])
          .add(row.read<String>('task_id'));
    }
    return rows
        .map(
          (row) => TaskSequence(
            id: row.read<String>('id'),
            name: row.read<String>('name'),
            taskIds: taskIdsBySequence[row.read<String>('id')] ?? const [],
            createdAt: DateTime.parse(row.read<String>('created_at')),
            updatedAt: DateTime.parse(row.read<String>('updated_at')),
          ),
        )
        .toList();
  }

  Future<TaskSequence> addSequence(String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) throw ArgumentError('Sequence name is required');
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.customInsert(
      'INSERT INTO task_sequences(id,name,created_at,updated_at) VALUES(?,?,?,?)',
      variables: [
        Variable.withString(id),
        Variable.withString(cleaned),
        Variable.withString(now),
        Variable.withString(now),
      ],
    );
    return (await sequences()).firstWhere((sequence) => sequence.id == id);
  }

  Future<void> renameSequence(TaskSequence previous, String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) throw ArgumentError('Sequence name is required');
    final count = await db.customUpdate(
      '''
      UPDATE task_sequences SET name=?,updated_at=? WHERE id=? AND updated_at=?
    ''',
      variables: [
        Variable.withString(cleaned),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
        Variable.withString(previous.id),
        Variable.withString(previous.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (count != 1) throw StateError('Sequence changed elsewhere. Reopen it.');
  }

  Future<void> deleteSequence(TaskSequence previous) async {
    final deleted = await db.customUpdate(
      'DELETE FROM task_sequences WHERE id=? AND updated_at=?',
      variables: [
        Variable.withString(previous.id),
        Variable.withString(previous.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (deleted != 1) {
      throw StateError('Sequence changed elsewhere. Reopen it.');
    }
  }

  Future<void> setSequenceTasks(
    TaskSequence previous,
    List<String> taskIds,
  ) async {
    if (taskIds.length != taskIds.toSet().length) {
      throw ArgumentError('A task may appear only once in a sequence');
    }
    await db.transaction(() async {
      final current = await db
          .customSelect(
            'SELECT updated_at FROM task_sequences WHERE id=?',
            variables: [Variable.withString(previous.id)],
          )
          .getSingleOrNull();
      if (current == null ||
          current.read<String>('updated_at') !=
              previous.updatedAt.toUtc().toIso8601String()) {
        throw StateError('Sequence changed elsewhere. Reopen it.');
      }
      await db.customUpdate(
        'DELETE FROM sequence_tasks WHERE sequence_id=?',
        variables: [Variable.withString(previous.id)],
      );
      for (var position = 0; position < taskIds.length; position++) {
        await db.customInsert(
          '''
          INSERT INTO sequence_tasks(sequence_id,task_id,position) VALUES(?,?,?)
        ''',
          variables: [
            Variable.withString(previous.id),
            Variable.withString(taskIds[position]),
            Variable.withInt(position),
          ],
        );
      }
      await db.customUpdate(
        'UPDATE task_sequences SET updated_at=? WHERE id=?',
        variables: [
          Variable.withString(DateTime.now().toUtc().toIso8601String()),
          Variable.withString(previous.id),
        ],
      );
    });
  }

  Future<List<FixedEvent>> events() => _eventsMatching();

  Future<List<FixedEvent>> _eventsMatching({
    String where = '',
    List<Variable> variables = const [],
    int? limit,
  }) async {
    final rows = await db
        .customSelect(
          '''SELECT e.* FROM fixed_events e LEFT JOIN projects p ON p.id=e.project_id
          LEFT JOIN categories c ON c.id=e.category_id
          WHERE e.deleted_at IS NULL AND (e.project_id IS NULL OR (p.deleted_at IS NULL))
          AND (e.category_id IS NULL OR (c.deleted_at IS NULL))
          $where ORDER BY e.starts_at ${limit == null ? '' : 'LIMIT ?'}''',
          variables: [...variables, if (limit != null) Variable.withInt(limit)],
        )
        .get();
    return rows.map(_eventFromRow).toList();
  }

  Future<FixedEvent> addEvent(EventDraft draft) => db.transaction(() async {
    final id = await _insertEvent(draft);
    return (await events()).firstWhere((event) => event.id == id);
  });

  Future<String> _insertEvent(EventDraft draft) async {
    _validateEvent(draft);
    await _checkAssignment(draft.categoryId, draft.projectId);
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.customInsert(
      '''
      INSERT INTO fixed_events(
        id,title,notes,starts_at,ends_at,created_at,updated_at,
        location,all_day,category_id,project_id,color_value,icon_name,reminder_minutes,
        recurrence_kind,recurrence_interval,recurrence_weekdays,recurrence_until,
        series_family_id,active_from_date,details_json)
      VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    ''',
      variables: [
        Variable.withString(id),
        Variable.withString(draft.title.trim()),
        Variable.withString(draft.notes),
        Variable.withString(draft.startsAt.toUtc().toIso8601String()),
        Variable.withString(draft.endsAt.toUtc().toIso8601String()),
        Variable.withString(now),
        Variable.withString(now),
        ..._eventExtraVariables(draft),
        Variable.withString(id),
        Variable.withString(localDate(draft.startsAt.toLocal())),
        Variable.withString(
          jsonEncode(draft.details.map((item) => item.toJson()).toList()),
        ),
      ],
    );
    if (draft.alarm != null) {
      await saveAlarm(
        draft.alarm!,
        eventId: id,
        expectedRevision: draft.alarmReviewRevision,
      );
    }
    return id;
  }

  Future<void> updateEvent(
    FixedEvent previous,
    EventDraft draft, {
    bool moveSeriesAnchor = false,
  }) => db.transaction(() async {
    _validateEvent(draft);
    await _checkAssignment(draft.categoryId, draft.projectId);
    final changed = await db.customUpdate(
      '''
      UPDATE fixed_events SET title=?,notes=?,starts_at=?,ends_at=?,updated_at=?,
        location=?,all_day=?,category_id=?,project_id=?,color_value=?,icon_name=?,
        reminder_minutes=?,recurrence_kind=?,recurrence_interval=?,
        recurrence_weekdays=?,recurrence_until=?,details_json=?,active_from_date=?
      WHERE id=? AND updated_at=? AND deleted_at IS NULL
    ''',
      variables: [
        Variable.withString(draft.title.trim()),
        Variable.withString(draft.notes),
        Variable.withString(draft.startsAt.toUtc().toIso8601String()),
        Variable.withString(draft.endsAt.toUtc().toIso8601String()),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
        ..._eventExtraVariables(draft),
        Variable.withString(
          jsonEncode(draft.details.map((item) => item.toJson()).toList()),
        ),
        Variable<String>(
          moveSeriesAnchor
              ? localDate(draft.startsAt.toLocal())
              : previous.activeFromDate,
        ),
        Variable.withString(previous.id),
        Variable.withString(previous.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (changed != 1) throw StateError('Event changed or is in Trash');
    if (draft.alarm != null) {
      await saveAlarm(
        draft.alarm!,
        eventId: previous.id,
        expectedRevision: draft.alarmReviewRevision,
      );
    }
  });

  Future<void> deleteEvent(String id) async {
    await moveToTrash(TrashKind.event, id);
  }

  Future<List<WorkSession>> sessions() => _sessionsMatching();

  Future<List<WorkSession>> _sessionsMatching({
    String where = '',
    List<Variable> variables = const [],
    int? limit,
  }) async {
    final rows = await db
        .customSelect(
          '''SELECT w.* FROM work_sessions w
          JOIN tasks t ON t.id=w.task_id
          LEFT JOIN recurrence_occurrences o ON o.task_id=t.id
          LEFT JOIN recurrence_series s ON s.id=o.series_id
          LEFT JOIN categories c ON c.id=t.category_id
          LEFT JOIN projects p ON p.id=t.project_id
          WHERE w.deleted_at IS NULL
            AND t.deleted_at IS NULL AND t.archived_at IS NULL
            AND (s.id IS NULL OR (s.deleted_at IS NULL AND s.archived_at IS NULL))
            AND (c.id IS NULL OR c.deleted_at IS NULL)
            AND (p.id IS NULL OR p.deleted_at IS NULL)
          $where ORDER BY w.starts_at ${limit == null ? '' : 'LIMIT ?'}''',
          variables: [...variables, if (limit != null) Variable.withInt(limit)],
        )
        .get();
    return rows
        .map(
          (r) => WorkSession(
            id: r.read<String>('id'),
            taskId: r.read<String>('task_id'),
            startsAt: DateTime.parse(r.read<String>('starts_at')),
            endsAt: DateTime.parse(r.read<String>('ends_at')),
            outcome: SessionOutcome.values.byName(r.read<String>('outcome')),
            actualStartedAt: _parseNullable(
              r.read<String?>('actual_started_at'),
            ),
            createdAt: DateTime.parse(r.read<String>('created_at')),
            updatedAt: DateTime.parse(r.read<String>('updated_at')),
          ),
        )
        .toList();
  }

  Future<WorkSession> addSession(SessionDraft draft) async {
    final id = await _insertSession(draft);
    return (await sessions()).firstWhere((session) => session.id == id);
  }

  Future<String> _insertSession(SessionDraft draft) async {
    _validateSession(draft);
    final task = await db
        .customSelect(
          '''
      SELECT 1 FROM tasks t LEFT JOIN categories c ON c.id=t.category_id
      LEFT JOIN projects p ON p.id=t.project_id
      LEFT JOIN recurrence_occurrences o ON o.task_id=t.id
      LEFT JOIN recurrence_series s ON s.id=o.series_id
      WHERE t.id=? AND t.deleted_at IS NULL AND t.archived_at IS NULL
        AND (s.id IS NULL OR (s.deleted_at IS NULL AND s.archived_at IS NULL))
        AND (c.id IS NULL OR c.deleted_at IS NULL)
        AND (p.id IS NULL OR p.deleted_at IS NULL)
    ''',
          variables: [Variable.withString(draft.taskId)],
        )
        .getSingleOrNull();
    if (task == null) throw StateError('Task is unavailable for scheduling');
    final id = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.customInsert(
      '''
      INSERT INTO work_sessions(id,task_id,starts_at,ends_at,outcome,actual_started_at,created_at,updated_at)
      VALUES(?,?,?,?,?,?,?,?)
    ''',
      variables: [
        Variable.withString(id),
        Variable.withString(draft.taskId),
        Variable.withString(draft.startsAt.toUtc().toIso8601String()),
        Variable.withString(draft.endsAt.toUtc().toIso8601String()),
        Variable.withString(draft.outcome.name),
        Variable<String>(
          draft.outcome == SessionOutcome.inProgress ? now : null,
        ),
        Variable.withString(now),
        Variable.withString(now),
      ],
    );
    return id;
  }

  Future<void> updateSession(WorkSession previous, SessionDraft draft) async {
    _validateSession(draft);
    final now = DateTime.now().toUtc().toIso8601String();
    final actualStart =
        previous.actualStartedAt?.toUtc().toIso8601String() ??
        (draft.outcome == SessionOutcome.inProgress ? now : null);
    await db.transaction(() async {
      final updated = await db.customUpdate(
        '''
      UPDATE work_sessions SET task_id=?,starts_at=?,ends_at=?,outcome=?,actual_started_at=?,updated_at=?
      WHERE id=? AND updated_at=? AND deleted_at IS NULL
    ''',
        variables: [
          Variable.withString(draft.taskId),
          Variable.withString(draft.startsAt.toUtc().toIso8601String()),
          Variable.withString(draft.endsAt.toUtc().toIso8601String()),
          Variable.withString(draft.outcome.name),
          Variable<String>(actualStart),
          Variable.withString(now),
          Variable.withString(previous.id),
          Variable.withString(previous.updatedAt.toUtc().toIso8601String()),
        ],
      );
      if (updated != 1) {
        throw StateError(
          'This work session changed elsewhere. Reopen it before saving.',
        );
      }
      final nextStart = draft.startsAt.toUtc();
      final nextEnd = draft.endsAt.toUtc();
      if (previous.startsAt != nextStart || previous.endsAt != nextEnd) {
        await _recordOperation(
          type: ScheduleOperationType.move,
          source: ScheduleChangeSource.manual,
          scope: 'session:${previous.id}',
          changes: [
            ScheduleHistoryChange(
              targetKind: ScheduleTargetKind.session,
              targetId: previous.id,
              beforeStartsAt: previous.startsAt,
              beforeEndsAt: previous.endsAt,
              afterStartsAt: nextStart,
              afterEndsAt: nextEnd,
              beforeUpdatedAt: previous.updatedAt,
              afterUpdatedAt: DateTime.parse(now),
            ),
          ],
        );
      }
    });
  }

  Future<void> deleteSession(String id) async {
    await moveToTrash(TrashKind.session, id);
  }

  Future<void> deletePlannedSession(WorkSession previous) => db.transaction(
    () async {
      final row = await db
          .customSelect(
            "SELECT 1 FROM work_sessions WHERE id=? AND updated_at=? AND outcome='upcoming' AND actual_started_at IS NULL AND deleted_at IS NULL",
            variables: [
              Variable.withString(previous.id),
              Variable.withString(previous.updatedAt.toUtc().toIso8601String()),
            ],
          )
          .getSingleOrNull();
      if (row == null) {
        throw StateError('This session changed. Reopen it before deleting.');
      }
      await deleteSession(previous.id);
    },
  );

  void _validateSession(SessionDraft draft) {
    if (!draft.endsAt.isAfter(draft.startsAt)) {
      throw ArgumentError('Session end must be after its start');
    }
  }

  void _validateEvent(EventDraft draft) {
    if (draft.title.trim().isEmpty) {
      throw ArgumentError('Event title is required');
    }
    if (!draft.endsAt.isAfter(draft.startsAt)) {
      throw ArgumentError('Event end must be after its start');
    }
    if (draft.reminderMinutes != null && draft.reminderMinutes! < 0) {
      throw ArgumentError('Reminder must be nonnegative');
    }
    for (final detail in draft.details) {
      if (detail.typeId == 'meeting-link' && detail.value.trim().isNotEmpty) {
        final uri = Uri.tryParse(detail.value.trim());
        if (uri == null ||
            !const ['http', 'https'].contains(uri.scheme) ||
            uri.host.isEmpty) {
          throw ArgumentError('Meeting link must be an HTTP or HTTPS URL');
        }
      }
    }
    final repeat = draft.repeat;
    if (repeat != null) {
      RecurrenceRule(
        kind: RecurrenceKind.values.byName(repeat.kind.name),
        startDate: localDate(draft.startsAt.toLocal()),
        interval: repeat.interval,
        weekdays: repeat.weekdays,
        endDate: repeat.untilDate,
      );
    }
  }

  LifeTask _taskFromRow(QueryRow r) => LifeTask(
    id: r.read<String>('id'),
    title: r.read<String>('title'),
    notes: r.read<String>('notes'),
    status: TaskStatus.values.byName(r.read<String>('status')),
    priority: r.read<int>('priority'),
    categoryId: r.read<String?>('category_id'),
    projectId: r.read<String?>('project_id'),
    scheduledDate: r.read<String?>('scheduled_date'),
    deadlineDate: r.read<String?>('deadline_date'),
    createdAt: DateTime.parse(r.read<String>('created_at')),
    updatedAt: DateTime.parse(r.read<String>('updated_at')),
    storedRevision: r.read<String>('updated_at'),
    completedAt: _parseNullable(r.read<String?>('completed_at')),
    plannedDurationMinutes: r.read<int?>('planned_duration_minutes'),
    remainingWorkMinutes: r.read<int?>('remaining_work_minutes'),
    schedulingLocked: r.read<int>('scheduling_locked') == 1,
    recurrenceSeriesId: r.read<String?>('recurrence_series_id'),
    recurrenceFamilyId: r.data['recurrence_family_id'] as String?,
    recurrenceOrdinal: r.read<int?>('recurrence_ordinal'),
    nominalDate: r.read<String?>('nominal_date'),
    recurrenceDisposition: r.read<String?>('recurrence_disposition'),
    recurrenceEdited: r.read<int?>('recurrence_edited') == 1,
    recurrenceRescheduled: r.read<int?>('recurrence_rescheduled') == 1,
    recurrenceKindName: r.read<String?>('recurrence_kind'),
    notification: r.data['notification_json'] is String
        ? TaskNotification.fromJson(
            jsonDecode(r.data['notification_json'] as String)
                as Map<String, dynamic>,
          )
        : const TaskNotification(),
  );

  DateTime? _parseNullable(String? value) =>
      value == null ? null : DateTime.parse(value);

  Future<Category> addCategory(String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) throw ArgumentError('Category name is required');
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await db.customInsert(
      'INSERT INTO categories(id,name,created_at,updated_at) VALUES(?,?,?,?)',
      variables: [
        Variable.withString(id),
        Variable.withString(cleaned),
        Variable.withString(now.toIso8601String()),
        Variable.withString(now.toIso8601String()),
      ],
    );
    return Category(id: id, name: cleaned, createdAt: now);
  }

  Future<void> renameCategory(String id, String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) throw ArgumentError('Category name is required');
    await db.customUpdate(
      'UPDATE categories SET name=?, updated_at=? WHERE id=?',
      variables: [
        Variable.withString(cleaned),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
        Variable.withString(id),
      ],
    );
  }

  Future<void> setCategoryEventColor(String id, int? color) async {
    await db.customUpdate(
      'UPDATE categories SET event_color=?,updated_at=? WHERE id=? AND deleted_at IS NULL',
      variables: [
        Variable<int>(color),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
        Variable.withString(id),
      ],
    );
  }

  Future<List<EventDetailType>> eventDetailTypes() async {
    final rows = await db
        .customSelect(
          'SELECT id,name FROM event_detail_types ORDER BY name COLLATE NOCASE',
        )
        .get();
    return rows
        .map(
          (row) => EventDetailType(
            id: row.read<String>('id'),
            name: row.read<String>('name'),
          ),
        )
        .toList();
  }

  Future<EventDetailType> addEventDetailType(String name) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 60) {
      throw ArgumentError('Enter a detail type name up to 60 characters');
    }
    final id = _uuid.v4();
    await db.customInsert(
      'INSERT INTO event_detail_types(id,name,created_at) VALUES(?,?,?)',
      variables: [
        Variable.withString(id),
        Variable.withString(clean),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
      ],
    );
    return EventDetailType(id: id, name: clean);
  }

  Future<void> deleteEventDetailType(String id) async {
    await db.customStatement('DELETE FROM event_detail_types WHERE id=?', [id]);
  }

  Future<Project> addProject(String categoryId, String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) throw ArgumentError('Project name is required');
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await db.customInsert(
      'INSERT INTO projects(id,category_id,name,created_at,updated_at) VALUES(?,?,?,?,?)',
      variables: [
        Variable.withString(id),
        Variable.withString(categoryId),
        Variable.withString(cleaned),
        Variable.withString(now.toIso8601String()),
        Variable.withString(now.toIso8601String()),
      ],
    );
    return Project(
      id: id,
      categoryId: categoryId,
      name: cleaned,
      createdAt: now,
    );
  }

  Future<void> renameProject(String id, String name) async {
    final cleaned = name.trim();
    if (cleaned.isEmpty) throw ArgumentError('Project name is required');
    await db.customUpdate(
      'UPDATE projects SET name=?, updated_at=? WHERE id=?',
      variables: [
        Variable.withString(cleaned),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
        Variable.withString(id),
      ],
    );
  }

  Future<LifeTask> addTask(TaskDraft draft) async {
    final id = await _insertTask(draft);
    return (await tasks()).firstWhere((task) => task.id == id);
  }

  Future<String> _insertTask(TaskDraft draft) async {
    _validate(draft);
    if (draft.notification != null) {
      TaskNotification.fromJson(draft.notification!.toJson());
    }
    final now = _taskClock().toUtc();
    final id = _uuid.v4();
    await db.transaction(() async {
      await _checkAssignment(draft.categoryId, draft.projectId);
      await db.customInsert(
        '''
        INSERT INTO tasks(id,title,notes,status,priority,category_id,project_id,scheduled_date,deadline_date,created_at,updated_at,completed_at,planned_duration_minutes,remaining_work_minutes,scheduling_locked)
        VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
      ''',
        variables: _taskValues(
          id,
          draft,
          now,
          now,
          draft.status == TaskStatus.completed ? now : null,
        ),
      );
      await _writeTaskNotification(id, draft.notification);
      if (draft.alarm != null) {
        await saveAlarm(
          draft.alarm!,
          taskId: id,
          expectedRevision: draft.alarmReviewRevision,
        );
      }
    });
    return id;
  }

  /// Starting ordinary work changes task status only. Focus work uses the
  /// separate timer path, so ordinary Start Task never invents actual time.
  Future<void> setTaskWorking(LifeTask task, bool working) async {
    if (!task.isOpen) throw StateError('Closed tasks cannot be started');
    final status = working ? TaskStatus.inProgress : TaskStatus.onHold;
    final changed = await db.customUpdate(
      '''UPDATE tasks SET status=?,updated_at=?
      WHERE id=? AND updated_at=? AND deleted_at IS NULL AND archived_at IS NULL''',
      variables: [
        Variable.withString(status.name),
        Variable.withString(
          _nextTaskRevision(task.updatedAt).toIso8601String(),
        ),
        Variable.withString(task.id),
        Variable.withString(task.revision),
      ],
    );
    if (changed != 1) throw StateError('Task changed; reload it');
  }

  /// Creates a series and its first task in one transaction. Later fixed-date
  /// occurrences are created only when a caller requests their date window.
  Future<LifeTask> addRecurringTask(
    TaskDraft draft,
    RecurrenceRule rule, {
    List<String> progressiveSteps = const [],
    bool repeatPlanAtEnd = false,
  }) async {
    _validate(draft);
    if (draft.status != TaskStatus.notStarted ||
        draft.scheduledDate != rule.startDate) {
      throw ArgumentError('A recurring task must start on its planned date');
    }
    final first = rule.kind == RecurrenceKind.afterCompletion
        ? RecurrenceSlot(rule.startDate, 0)
        : rule
              .between(
                rule.startDate,
                RecurrenceRule.shiftDate(rule.startDate, 7 * rule.interval),
              )
              .firstOrNull;
    if (first == null) {
      throw ArgumentError('The recurrence has no first occurrence');
    }
    if (progressiveSteps.isNotEmpty &&
        (rule.kind == RecurrenceKind.afterCompletion ||
            progressiveSteps.any((step) => step.trim().isEmpty))) {
      throw ArgumentError(
        'A study plan needs scheduled recurrence and nonempty steps',
      );
    }
    final seriesId = _uuid.v4();
    final now = DateTime.now().toUtc().toIso8601String();
    final deadlineOffset = draft.deadlineDate == null
        ? null
        : RecurrenceRule.daysBetween(rule.startDate, draft.deadlineDate!);
    await db.transaction(() async {
      await _checkAssignment(draft.categoryId, draft.projectId);

      await db.customInsert(
        '''INSERT INTO recurrence_series(
          id,family_id,active_from_date,kind,start_date,interval,weekdays,end_date,max_occurrences,
          title,notes,priority,category_id,project_id,deadline_offset_days,
          planned_duration_minutes,remaining_work_minutes,scheduling_locked,
          created_at,updated_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
        variables: [
          Variable.withString(seriesId),
          Variable.withString(seriesId),
          Variable.withString(rule.startDate),
          Variable.withString(rule.kind.name),
          Variable.withString(rule.startDate),
          Variable.withInt(rule.interval),
          Variable.withString((rule.weekdays.toList()..sort()).join(',')),
          Variable<String>(rule.endDate),
          Variable<int>(rule.maxOccurrences),
          Variable.withString(draft.title.trim()),
          Variable.withString(draft.notes),
          Variable.withInt(draft.priority),
          Variable<String>(draft.categoryId),
          Variable<String>(draft.projectId),
          Variable<int>(deadlineOffset),
          Variable<int>(draft.plannedDurationMinutes),
          Variable<int>(draft.remainingWorkMinutes),
          Variable.withInt(draft.schedulingLocked ? 1 : 0),
          Variable.withString(now),
          Variable.withString(now),
        ],
      );
      final series = await db
          .customSelect(
            'SELECT * FROM recurrence_series WHERE id=?',
            variables: [Variable.withString(seriesId)],
          )
          .getSingle();
      await _insertOccurrence(series, first);
      if (draft.notification != null) {
        final task = await db
            .customSelect(
              'SELECT task_id FROM recurrence_occurrences WHERE series_id=? AND ordinal=?',
              variables: [
                Variable.withString(seriesId),
                Variable.withInt(first.ordinal),
              ],
            )
            .getSingle();
        await _writeTaskNotification(
          task.read<String>('task_id'),
          draft.notification,
        );
      }
      if (progressiveSteps.isNotEmpty) {
        await _writeProgressivePlan(
          seriesId,
          progressiveSteps.map((step) => step.trim()).toList(),
          repeatPlanAtEnd,
          now,
        );
        await _refreshProgressiveAssignments(seriesId);
      }
      if (draft.alarm != null) {
        await saveAlarm(
          draft.alarm!,
          seriesId: draft.alarm!.mode == 'custom' ? null : seriesId,
          taskId: draft.alarm!.mode == 'custom'
              ? (await db
                        .customSelect(
                          'SELECT task_id FROM recurrence_occurrences WHERE series_id=? AND ordinal=?',
                          variables: [
                            Variable.withString(seriesId),
                            Variable.withInt(first.ordinal),
                          ],
                        )
                        .getSingle())
                    .read<String>('task_id')
              : null,
          expectedRevision: draft.alarmReviewRevision,
        );
      }
    });
    return (await tasks()).firstWhere(
      (task) => task.recurrenceSeriesId == seriesId,
    );
  }

  Future<LifeTask> addRecurringTaskWithComposition(
    TaskDraft draft,
    RecurrenceRule rule, {
    dynamic progressiveSteps = const <String>[],
    dynamic repeatPlanAtEnd = false,
    List<DraftChecklistGroup> groups = const [],
    List<String> checklist = const [],
    List<TaskDraft> subtasks = const [],
    List<DraftTaskResource> resources = const [],
  }) async {
    final steps = progressiveSteps is List<String>
        ? progressiveSteps
        : progressiveSteps is List
        ? progressiveSteps.map((s) => s.toString()).toList()
        : progressiveSteps is int
        ? List.generate(progressiveSteps, (i) => 'Step ${i + 1}')
        : const <String>[];
    final bool repeatEnd = repeatPlanAtEnd == true;
    return await db.transaction(() async {
      final task = await addRecurringTask(
        draft,
        rule,
        progressiveSteps: steps,
        repeatPlanAtEnd: repeatEnd,
      );
      for (final group in groups) {
        final saved = await addChecklistGroup(task.id, group.title);
        for (final title in group.items) {
          await addChecklistItem(task.id, title, groupId: saved.id);
        }
      }
      for (final title in checklist) {
        await addChecklistItem(task.id, title);
      }
      for (final child in subtasks) {
        await addSubtask(task, child);
      }
      await addDraftResources(task.id, resources);
      return task;
    });
  }

  /// Materializes only the requested civil-date window. Existing occurrence
  /// rows, including skipped/deleted tombstones, are never regenerated.
  Future<int> ensureRecurringTasks(String fromDate, String throughDate) async {
    final span = RecurrenceRule.daysBetween(fromDate, throughDate);
    if (span < 0 || span > 93) {
      throw ArgumentError('Request a recurrence window of at most 94 days');
    }
    var materializedCount = 0;
    await db.transaction(() async {
      final seriesRows = await db
          .customSelect(
            "SELECT s.* FROM recurrence_series s "
            'LEFT JOIN categories c ON c.id=s.category_id '
            'LEFT JOIN projects p ON p.id=s.project_id '
            "WHERE s.kind <> 'afterCompletion' "
            'AND s.deleted_at IS NULL AND s.archived_at IS NULL '
            'AND (c.id IS NULL OR c.deleted_at IS NULL) '
            'AND (p.id IS NULL OR p.deleted_at IS NULL) '
            'AND start_date <= ? AND (end_date IS NULL OR end_date >= ?) '
            'AND active_from_date <= ? '
            'AND (active_through_date IS NULL OR active_through_date >= ?)',
            variables: [
              Variable.withString(throughDate),
              Variable.withString(fromDate),
              Variable.withString(throughDate),
              Variable.withString(fromDate),
            ],
          )
          .get();
      for (final series in seriesRows) {
        final rule = _ruleFromSeries(series);
        final activeFrom = series.read<String>('active_from_date');
        final activeThrough = series.read<String?>('active_through_date');
        final lower = fromDate.compareTo(activeFrom) < 0
            ? activeFrom
            : fromDate;
        final upper =
            activeThrough != null && throughDate.compareTo(activeThrough) > 0
            ? activeThrough
            : throughDate;
        for (final slot in rule.between(lower, upper)) {
          if (await _insertOccurrence(series, slot)) {
            materializedCount++;
          }
        }
      }
    });
    return materializedCount;
  }

  RecurrenceRule _ruleFromSeries(QueryRow row) => RecurrenceRule(
    kind: RecurrenceKind.values.byName(row.read<String>('kind')),
    startDate: row.read<String>('start_date'),
    interval: row.read<int>('interval'),
    weekdays: row.read<String>('weekdays').isEmpty
        ? const {}
        : row.read<String>('weekdays').split(',').map(int.parse).toSet(),
    endDate: row.read<String?>('end_date'),
    maxOccurrences: row.read<int?>('max_occurrences'),
  );

  Future<bool> _insertOccurrence(QueryRow series, RecurrenceSlot slot) async {
    final seriesId = series.read<String>('id');
    final existing = await db
        .customSelect(
          'SELECT id FROM recurrence_occurrences WHERE series_id=? AND ordinal=?',
          variables: [
            Variable.withString(seriesId),
            Variable.withInt(slot.ordinal),
          ],
        )
        .getSingleOrNull();
    if (existing != null) return false;
    final taskId = _uuid.v4();
    final occurrenceId = _uuid.v4();
    final now = DateTime.now().toUtc();
    final offset = series.read<int?>('deadline_offset_days');
    final draft = TaskDraft(
      title: series.read<String>('title'),
      notes: series.read<String>('notes'),
      priority: series.read<int>('priority'),
      categoryId: series.read<String?>('category_id'),
      projectId: series.read<String?>('project_id'),
      scheduledDate: slot.nominalDate,
      deadlineDate: offset == null
          ? null
          : RecurrenceRule.shiftDate(slot.nominalDate, offset),
      plannedDurationMinutes: series.read<int?>('planned_duration_minutes'),
      remainingWorkMinutes: series.read<int?>('remaining_work_minutes'),
      schedulingLocked: series.read<int>('scheduling_locked') == 1,
    );
    await db.customInsert(
      '''INSERT INTO tasks(id,title,notes,status,priority,category_id,
        project_id,scheduled_date,deadline_date,created_at,updated_at,
        completed_at,planned_duration_minutes,remaining_work_minutes,
        scheduling_locked) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
      variables: _taskValues(taskId, draft, now, now, null),
    );
    await db.customInsert(
      '''INSERT INTO recurrence_occurrences(id,series_id,ordinal,nominal_date,
        task_id,created_at,updated_at) VALUES(?,?,?,?,?,?,?)''',
      variables: [
        Variable.withString(occurrenceId),
        Variable.withString(seriesId),
        Variable.withInt(slot.ordinal),
        Variable.withString(slot.nominalDate),
        Variable.withString(taskId),
        Variable.withString(now.toIso8601String()),
        Variable.withString(now.toIso8601String()),
      ],
    );
    await _syncProgressiveAssignment(occurrenceId, forceFuture: false);
    return true;
  }

  Future<void> updateTask(
    LifeTask previous,
    TaskDraft draft, {
    Set<String> reviewedPrerequisiteIds = const {},
  }) async {
    _validate(draft);
    if (draft.notification != null) {
      TaskNotification.fromJson(draft.notification!.toJson());
    }
    final now = _taskClock().toUtc();
    final revision = _nextTaskRevision(previous.updatedAt);
    final completed = draft.status == TaskStatus.completed
        ? (previous.completedAt ?? now)
        : null;
    await db.transaction(() async {
      await _requireActiveTask(previous.id);
      if (previous.status == TaskStatus.completed &&
          draft.status != TaskStatus.completed) {
        await _checkRecurringReopen(previous.id);
      }
      await _checkAssignment(draft.categoryId, draft.projectId);
      if (draft.scheduledDate != null &&
          draft.scheduledDate != previous.scheduledDate) {
        final prerequisites = await db
            .customSelect(
              '''
          SELECT p.id,p.status,p.scheduled_date FROM task_dependencies d
          JOIN tasks p ON p.id=d.prerequisite_id WHERE d.task_id=?
        ''',
              variables: [Variable.withString(previous.id)],
            )
            .get();
        for (final prerequisite in prerequisites) {
          final day = prerequisite.read<String?>('scheduled_date');
          if (prerequisite.read<String>('status') ==
                  TaskStatus.completed.name ||
              (day != null && draft.scheduledDate!.compareTo(day) > 0)) {
            continue;
          }
          if (!reviewedPrerequisiteIds.contains(
            prerequisite.read<String>('id'),
          )) {
            throw StateError(
              'Prerequisites changed. Review the planned date again.',
            );
          }
        }
      }
      final updated = await db.customUpdate(
        '''
        UPDATE tasks SET title=?,notes=?,status=?,priority=?,category_id=?,project_id=?,scheduled_date=?,deadline_date=?,updated_at=?,completed_at=?,planned_duration_minutes=?,remaining_work_minutes=?,scheduling_locked=?
        WHERE id=? AND updated_at=? AND deleted_at IS NULL AND archived_at IS NULL
      ''',
        variables: [
          Variable.withString(draft.title.trim()),
          Variable.withString(draft.notes),
          Variable.withString(draft.status.name),
          Variable.withInt(draft.priority),
          Variable<String>(draft.categoryId),
          Variable<String>(draft.projectId),
          Variable<String>(draft.scheduledDate),
          Variable<String>(draft.deadlineDate),
          Variable.withString(revision.toIso8601String()),
          Variable<String>(completed?.toIso8601String()),
          Variable<int>(draft.plannedDurationMinutes),
          Variable<int>(draft.remainingWorkMinutes),
          Variable.withInt(draft.schedulingLocked ? 1 : 0),
          Variable.withString(previous.id),
          Variable.withString(previous.revision),
        ],
      );
      if (updated != 1) {
        throw StateError(
          'This task changed elsewhere. Reopen it before saving.',
        );
      }
      await _writeTaskNotification(previous.id, draft.notification);
      await replaceTaskAlarm(previous, draft);
      if (previous.scheduledDate != draft.scheduledDate) {
        await _recordOperation(
          type: ScheduleOperationType.move,
          source: ScheduleChangeSource.manual,
          scope: 'task:${previous.id}',
          changes: [
            ScheduleHistoryChange(
              targetKind: ScheduleTargetKind.task,
              targetId: previous.id,
              beforeDate: previous.scheduledDate,
              afterDate: draft.scheduledDate,
              beforeUpdatedAt: previous.updatedAt,
              afterUpdatedAt: revision,
            ),
          ],
        );
      }
      if (previous.status != TaskStatus.completed &&
          draft.status == TaskStatus.completed) {
        await _advanceCompletionSeries(previous.id, now);
      }
    });
  }

  Future<void> setComplete(LifeTask task, bool complete) async {
    final now = _taskClock().toUtc();
    await db.transaction(() async {
      await _requireActiveTask(task.id);
      final current = await db
          .customSelect(
            'SELECT status,updated_at FROM tasks WHERE id=?',
            variables: [Variable.withString(task.id)],
          )
          .getSingle();
      final status = current.read<String>('status');
      if (status == TaskStatus.cancelled.name) {
        throw StateError('Cancelled tasks cannot change completion.');
      }
      final expected = task.revision;
      if (current.read<String>('updated_at') != expected) {
        throw StateError(
          'This task changed elsewhere. Reopen it before changing completion.',
        );
      }
      // A current snapshot may repeat its desired state without another write.
      // Stale repository snapshots still reject, including after completion.
      if ((status == TaskStatus.completed.name) == complete) return;
      if (!complete) await _checkRecurringReopen(task.id);
      final updated = await db.customUpdate(
        'UPDATE tasks SET status=?,completed_at=?,updated_at=? WHERE id=? AND updated_at=? AND deleted_at IS NULL AND archived_at IS NULL',
        variables: [
          Variable.withString(
            complete ? TaskStatus.completed.name : TaskStatus.notStarted.name,
          ),
          Variable<String>(complete ? now.toIso8601String() : null),
          Variable.withString(
            _nextTaskRevision(task.updatedAt).toIso8601String(),
          ),
          Variable.withString(task.id),
          Variable.withString(expected),
        ],
      );
      if (updated != 1) {
        throw StateError(
          'This task changed elsewhere. Reopen it before changing completion.',
        );
      }
      if (complete) {
        await _advanceCompletionSeries(task.id, now);
      }
    });
  }

  Future<void> _checkRecurringReopen(String taskId) async {
    final later = await db
        .customSelect(
          '''SELECT 1 FROM recurrence_occurrences current
        JOIN recurrence_series s ON s.id=current.series_id
        JOIN recurrence_series later_s ON later_s.family_id=s.family_id
        JOIN recurrence_occurrences later ON later.series_id=later_s.id
        WHERE current.task_id=? AND s.kind='afterCompletion'
          AND (later_s.created_at>s.created_at OR
            (later_s.id=s.id AND later.ordinal>current.ordinal)) LIMIT 1''',
          variables: [Variable.withString(taskId)],
        )
        .getSingleOrNull();
    if (later != null) {
      throw StateError(
        'A later occurrence already exists. Resolve it before reopening this task.',
      );
    }
  }

  Future<void> _advanceCompletionSeries(
    String taskId,
    DateTime completedAt,
  ) async {
    final row = await db
        .customSelect(
          '''SELECT s.*, o.ordinal FROM recurrence_occurrences o
        JOIN recurrence_series s ON s.id=o.series_id
        WHERE o.task_id=? AND s.kind='afterCompletion'
          AND s.deleted_at IS NULL AND s.archived_at IS NULL ''',
          variables: [Variable.withString(taskId)],
        )
        .getSingleOrNull();
    if (row == null) return;
    final nextOrdinal = row.read<int>('ordinal') + 1;
    final rule = _ruleFromSeries(row);
    if (rule.maxOccurrences != null && nextOrdinal >= rule.maxOccurrences!) {
      return;
    }
    final nextDate = rule.nextAfterCompletion(localDate(completedAt.toLocal()));
    if (rule.endDate != null && nextDate.compareTo(rule.endDate!) > 0) {
      return;
    }
    final activeThrough = row.read<String?>('active_through_date');
    if (activeThrough != null && nextDate.compareTo(activeThrough) > 0) {
      return;
    }
    await _insertOccurrence(row, RecurrenceSlot(nextDate, nextOrdinal));
  }

  Future<void> deleteTask(String id) async {
    await moveToTrash(TrashKind.task, id);
  }

  Future<void> skipRecurringOccurrence(LifeTask task, {bool? carryPlan}) async {
    if (task.recurrenceSeriesId == null) {
      throw ArgumentError('This task is not a recurring occurrence');
    }
    if (!task.isOpen) {
      throw StateError('Only a pending occurrence can be skipped');
    }
    final now = _nextTaskRevision(task.updatedAt).toIso8601String();
    await db.transaction(() async {
      final updated = await db.customUpdate(
        '''UPDATE tasks SET status='cancelled',completed_at=NULL,updated_at=?
          WHERE id=? AND updated_at=?''',
        variables: [
          Variable.withString(now),
          Variable.withString(task.id),
          Variable.withString(task.revision),
        ],
      );
      if (updated != 1) {
        throw StateError('This occurrence changed elsewhere. Reopen it first.');
      }
      final marked = await db.customUpdate(
        '''UPDATE recurrence_occurrences
          SET disposition='skipped',updated_at=? WHERE task_id=?''',
        variables: [Variable.withString(now), Variable.withString(task.id)],
      );
      if (marked != 1) {
        throw StateError('The recurrence link is missing');
      }
      if (carryPlan != null) {
        final family = await _progressiveFamily(task.id);
        if (family != null && await progressivePlan(task.id) != null) {
          final occurrence = await db
              .customSelect(
                'SELECT id FROM recurrence_occurrences WHERE task_id=?',
                variables: [Variable.withString(task.id)],
              )
              .getSingle();
          await _syncProgressiveAssignment(
            occurrence.read<String>('id'),
            forceFuture: false,
          );
          await db.customUpdate(
            '''UPDATE progressive_plan_assignments
            SET carry_forward=?,updated_at=? WHERE occurrence_id=?''',
            variables: [
              Variable.withInt(carryPlan ? 1 : 0),
              Variable.withString(now),
              Variable.withString(occurrence.read<String>('id')),
            ],
          );
          await _refreshProgressiveAssignments(family);
        }
      }
    });
  }

  /// An after-completion series has no calculated successor after a skip.
  /// Resuming it requires an explicit planned day from the user.
  Future<LifeTask> resumeCompletionSeries(
    LifeTask skipped,
    String nextDate,
  ) async {
    if (skipped.recurrenceKindName != RecurrenceKind.afterCompletion.name ||
        skipped.recurrenceDisposition != 'skipped') {
      throw ArgumentError('Only a skipped completion-based series can resume');
    }
    if (RecurrenceRule.daysBetween(skipped.nominalDate!, nextDate) < 1) {
      throw ArgumentError('Resume day must follow the skipped occurrence');
    }
    final nextOrdinal = skipped.recurrenceOrdinal! + 1;
    await db.transaction(() async {
      final row = await db
          .customSelect(
            '''SELECT s.*, o.disposition, o.ordinal
          FROM recurrence_occurrences o
          JOIN recurrence_series s ON s.id=o.series_id
          WHERE o.task_id=?''',
            variables: [Variable.withString(skipped.id)],
          )
          .getSingleOrNull();
      if (row == null ||
          row.read<String>('disposition') != 'skipped' ||
          row.read<int>('ordinal') != skipped.recurrenceOrdinal) {
        throw StateError('The skipped occurrence changed elsewhere');
      }
      final rule = _ruleFromSeries(row);
      if (rule.maxOccurrences != null && nextOrdinal >= rule.maxOccurrences!) {
        throw StateError('The series has reached its occurrence limit');
      }
      if (rule.endDate != null && nextDate.compareTo(rule.endDate!) > 0) {
        throw StateError('The resume day is after the series end');
      }
      final activeThrough = row.read<String?>('active_through_date');
      if (activeThrough != null && nextDate.compareTo(activeThrough) > 0) {
        throw StateError('This series version has been superseded');
      }
      final later = await db
          .customSelect(
            '''SELECT 1 FROM recurrence_occurrences
          WHERE series_id=? AND ordinal>? LIMIT 1''',
            variables: [
              Variable.withString(skipped.recurrenceSeriesId!),
              Variable.withInt(skipped.recurrenceOrdinal!),
            ],
          )
          .getSingleOrNull();
      if (later != null) {
        throw StateError('The series already has a later occurrence');
      }
      await _insertOccurrence(row, RecurrenceSlot(nextDate, nextOrdinal));
    });
    return (await tasks()).singleWhere(
      (task) =>
          task.recurrenceSeriesId == skipped.recurrenceSeriesId &&
          task.recurrenceOrdinal == nextOrdinal,
    );
  }

  Future<void> deleteProject(String id) async {
    await moveToTrash(TrashKind.project, id);
  }

  Future<void> deleteCategory(String id) async {
    await moveToTrash(TrashKind.category, id);
  }

  List<Variable> _taskValues(
    String id,
    TaskDraft draft,
    DateTime created,
    DateTime updated,
    DateTime? completed,
  ) => [
    Variable.withString(id),
    Variable.withString(draft.title.trim()),
    Variable.withString(draft.notes),
    Variable.withString(draft.status.name),
    Variable.withInt(draft.priority),
    Variable<String>(draft.categoryId),
    Variable<String>(draft.projectId),
    Variable<String>(draft.scheduledDate),
    Variable<String>(draft.deadlineDate),
    Variable.withString(created.toIso8601String()),
    Variable.withString(updated.toIso8601String()),
    Variable<String>(completed?.toIso8601String()),
    Variable<int>(draft.plannedDurationMinutes),
    Variable<int>(draft.remainingWorkMinutes),
    Variable.withInt(draft.schedulingLocked ? 1 : 0),
  ];

  void _validate(TaskDraft draft) {
    if (draft.title.trim().isEmpty) {
      throw ArgumentError('Task title is required');
    }
    if (draft.priority < 0 || draft.priority > 3) {
      throw ArgumentError('Invalid priority');
    }
    if (draft.plannedDurationMinutes != null &&
        draft.plannedDurationMinutes! <= 0) {
      throw ArgumentError('Planned duration must be positive');
    }
    if (draft.remainingWorkMinutes != null && draft.remainingWorkMinutes! < 0) {
      throw ArgumentError('Remaining work cannot be negative');
    }
    for (final date in [draft.scheduledDate, draft.deadlineDate]) {
      if (date != null && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) {
        throw ArgumentError('Invalid date');
      }
    }
  }

  Future<void> _checkAssignment(String? categoryId, String? projectId) async {
    if (categoryId != null) {
      final category = await db
          .customSelect(
            'SELECT 1 FROM categories WHERE id=? AND deleted_at IS NULL',
            variables: [Variable.withString(categoryId)],
          )
          .getSingleOrNull();
      if (category == null) throw ArgumentError('Category is unavailable');
    }
    if (projectId == null) return;
    final rows = await db
        .customSelect(
          'SELECT category_id FROM projects WHERE id=? AND deleted_at IS NULL',
          variables: [Variable.withString(projectId)],
        )
        .get();
    if (rows.isEmpty || rows.single.read<String>('category_id') != categoryId) {
      throw ArgumentError('Project must belong to selected category');
    }
  }

  Future<void> _requireActiveTask(String id) async {
    final row = await db
        .customSelect(
          '''
      SELECT 1 FROM tasks t
      LEFT JOIN categories c ON c.id=t.category_id
      LEFT JOIN projects p ON p.id=t.project_id
      LEFT JOIN recurrence_occurrences o ON o.task_id=t.id
      LEFT JOIN recurrence_series s ON s.id=o.series_id
      WHERE t.id=? AND t.deleted_at IS NULL AND t.archived_at IS NULL
        AND (c.id IS NULL OR c.deleted_at IS NULL)
        AND (p.id IS NULL OR p.deleted_at IS NULL)
        AND (s.id IS NULL OR (s.deleted_at IS NULL AND s.archived_at IS NULL))
    ''',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    if (row == null) throw StateError('Task is archived or in Trash');
  }

  Future<AvailabilityPlan> availability() async {
    final weeklyRows = await db
        .customSelect(
          'SELECT weekday,start_minute,end_minute FROM availability_windows ORDER BY weekday,start_minute',
        )
        .get();
    final exceptionRows = await db
        .customSelect(
          'SELECT local_date,start_minute,end_minute FROM availability_exceptions ORDER BY local_date,start_minute',
        )
        .get();
    final weekly = <int, List<AvailabilityWindow>>{};
    for (final row in weeklyRows) {
      weekly
          .putIfAbsent(row.read<int>('weekday'), () => [])
          .add(
            AvailabilityWindow(
              row.read<int>('start_minute'),
              row.read<int>('end_minute'),
            ),
          );
    }
    final exceptions = <String, List<AvailabilityWindow>>{};
    for (final row in exceptionRows) {
      final date = row.read<String>('local_date');
      final start = row.read<int?>('start_minute');
      final end = row.read<int?>('end_minute');
      final windows = exceptions.putIfAbsent(date, () => []);
      if (start != null && end != null) {
        windows.add(AvailabilityWindow(start, end));
      }
    }
    return AvailabilityPlan(weekly: weekly, exceptions: exceptions);
  }

  Future<void> saveAvailability(AvailabilityPlan plan) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction(() async {
      await db.customUpdate('DELETE FROM availability_windows');
      await db.customUpdate('DELETE FROM availability_exceptions');
      for (final entry in plan.weekly.entries) {
        for (final window in entry.value) {
          await db.customInsert(
            'INSERT INTO availability_windows(id,weekday,start_minute,end_minute,created_at,updated_at) VALUES(?,?,?,?,?,?)',
            variables: [
              Variable.withString(_uuid.v4()),
              Variable.withInt(entry.key),
              Variable.withInt(window.startMinute),
              Variable.withInt(window.endMinute),
              Variable.withString(now),
              Variable.withString(now),
            ],
          );
        }
      }
      for (final entry in plan.exceptions.entries) {
        if (entry.value.isEmpty) {
          await db.customInsert(
            'INSERT INTO availability_exceptions(id,local_date,start_minute,end_minute,created_at,updated_at) VALUES(?,?,NULL,NULL,?,?)',
            variables: [
              Variable.withString(_uuid.v4()),
              Variable.withString(entry.key),
              Variable.withString(now),
              Variable.withString(now),
            ],
          );
        } else {
          for (final window in entry.value) {
            await db.customInsert(
              'INSERT INTO availability_exceptions(id,local_date,start_minute,end_minute,created_at,updated_at) VALUES(?,?,?,?,?,?)',
              variables: [
                Variable.withString(_uuid.v4()),
                Variable.withString(entry.key),
                Variable.withInt(window.startMinute),
                Variable.withInt(window.endMinute),
                Variable.withString(now),
                Variable.withString(now),
              ],
            );
          }
        }
      }
    });
  }

  Future<List<SeriesScheduleCollision>> scheduleSeriesCollisions(
    SchedulingPreview preview,
  ) async {
    final proposed = {
      for (final change in preview.changes)
        if (change.targetKind == ScheduleTargetKind.task)
          change.targetId: change.afterDate,
    };
    if (proposed.isEmpty) return const [];
    final rows = await db.customSelect('''
      SELECT t.id,t.status,t.scheduled_date,s.family_id,
        (EXISTS(SELECT 1 FROM work_sessions w WHERE w.task_id=t.id) OR
         EXISTS(SELECT 1 FROM task_dependencies d
           WHERE d.task_id=t.id OR d.prerequisite_id=t.id) OR
         EXISTS(SELECT 1 FROM sequence_tasks q WHERE q.task_id=t.id)) AS has_links
      FROM tasks t JOIN recurrence_occurrences o ON o.task_id=t.id
      JOIN recurrence_series s ON s.id=o.series_id
      WHERE o.disposition='active' AND t.status!='cancelled'
    ''').get();
    final byId = {for (final row in rows) row.read<String>('id'): row};
    final collisions = <SeriesScheduleCollision>[];
    for (final change in preview.changes.where(
      (item) =>
          item.targetKind == ScheduleTargetKind.task &&
          item.afterDate != null &&
          item.afterDate != item.beforeDate,
    )) {
      final target = byId[change.targetId];
      if (target == null) continue;
      final date = change.afterDate!;
      final family = target.read<String>('family_id');
      final others = rows
          .where((row) {
            final id = row.read<String>('id');
            return id != change.targetId &&
                row.read<String>('family_id') == family &&
                (proposed.containsKey(id)
                        ? proposed[id]
                        : row.read<String?>('scheduled_date')) ==
                    date;
          })
          .map((row) => row.read<String>('id'))
          .toList();
      if (others.isEmpty) continue;
      collisions.add(
        SeriesScheduleCollision(
          movedTaskId: change.targetId,
          plannedDate: date,
          existingTaskIds: others,
          canSkipMoved:
              target.read<String>('status') == TaskStatus.notStarted.name &&
              target.read<int>('has_links') == 0,
        ),
      );
    }
    return collisions;
  }

  Future<String> applySchedulingPreview(
    SchedulingPreview preview, {
    Map<String, SeriesCollisionChoice> seriesChoices = const {},
    List<SeriesScheduleCollision> expectedSeriesCollisions = const [],
  }) async {
    if (!preview.canApply) {
      throw StateError('The scheduling preview contains hard conflicts');
    }
    final operationId = _uuid.v4();
    await db.transaction(() async {
      final stale = <String>[];
      for (final change in preview.changes) {
        if (change.createsSession) {
          await _requireActiveTask(change.taskId!);
          final duplicate = await db
              .customSelect(
                'SELECT id FROM work_sessions WHERE id=?',
                variables: [Variable.withString(change.targetId)],
              )
              .get();
          if (duplicate.isNotEmpty) stale.add(change.targetId);
          continue;
        }
        final table = change.targetKind == ScheduleTargetKind.task
            ? 'tasks'
            : 'work_sessions';
        final row = await db
            .customSelect(
              'SELECT * FROM $table WHERE id=?',
              variables: [Variable.withString(change.targetId)],
            )
            .getSingleOrNull();
        if (row != null) {
          if (change.targetKind == ScheduleTargetKind.task) {
            await _requireActiveTask(change.targetId);
          } else {
            await _requireActiveTask(row.read<String>('task_id'));
            if (row.read<String?>('deleted_at') != null) {
              stale.add(change.targetId);
            }
          }
        }
        if (row == null ||
            DateTime.parse(row.read<String>('updated_at')) !=
                change.expectedUpdatedAt ||
            !_scheduleMatches(row, change)) {
          stale.add(change.targetId);
        }
      }

      // Revalidate interval conflicts at Apply against fixed events and other
      // sessions to catch changes added by Sync or background writers after preview.
      final changedSessionIds = preview.changes
          .where((c) => c.targetKind == ScheduleTargetKind.session)
          .map((c) => c.targetId)
          .toSet();
      final projectedEvents = <(String, String), List<FixedEvent>>{};
      for (final change in preview.changes) {
        if (change.afterStartsAt != null && change.afterEndsAt != null) {
          final startsAtIso = change.afterStartsAt!.toUtc().toIso8601String();
          final endsAtIso = change.afterEndsAt!.toUtc().toIso8601String();

          final start = change.afterStartsAt!;
          final end = change.afterEndsAt!;
          final window = (localDate(start.toLocal()), localDate(end.toLocal()));
          final occurrences = projectedEvents[window] ??=
              await eventOccurrences(
                window.$1,
                window.$2,
                showCancelled: false,
              );
          if (occurrences.any(
            (event) =>
                event.startsAt.isBefore(end) && event.endsAt.isAfter(start),
          )) {
            stale.add(change.targetId);
            continue;
          }

          final sessionQuery = changedSessionIds.isEmpty
              ? 'SELECT id FROM work_sessions WHERE deleted_at IS NULL AND starts_at < ? AND ends_at > ? LIMIT 1'
              : 'SELECT id FROM work_sessions WHERE deleted_at IS NULL AND id NOT IN (${changedSessionIds.map((_) => '?').join(',')}) AND starts_at < ? AND ends_at > ? LIMIT 1';
          final sessionVars = changedSessionIds.isEmpty
              ? [
                  Variable.withString(endsAtIso),
                  Variable.withString(startsAtIso),
                ]
              : [
                  ...changedSessionIds.map(Variable.withString),
                  Variable.withString(endsAtIso),
                  Variable.withString(startsAtIso),
                ];
          final conflictingSessions = await db
              .customSelect(sessionQuery, variables: sessionVars)
              .get();
          if (conflictingSessions.isNotEmpty) {
            stale.add(change.targetId);
          }
        }
      }
      if (stale.isNotEmpty) throw StaleSchedulePreviewException(stale);

      final seriesCollisions = await scheduleSeriesCollisions(preview);
      String collisionSignature(List<SeriesScheduleCollision> value) =>
          jsonEncode([
            for (final item in value)
              [item.movedTaskId, item.plannedDate, item.existingTaskIds],
          ]);
      if (collisionSignature(seriesCollisions) !=
          collisionSignature(expectedSeriesCollisions)) {
        throw StateError(
          'Recurring collisions changed. Generate a new preview.',
        );
      }
      for (final collision in seriesCollisions) {
        final choice = seriesChoices[collision.movedTaskId];
        if (choice == null ||
            choice == SeriesCollisionChoice.combine ||
            (choice == SeriesCollisionChoice.skipNew &&
                !collision.canSkipMoved)) {
          throw StateError('Review every recurring occurrence collision');
        }
      }

      final proposedTaskDays = <String, String?>{
        for (final change in preview.changes)
          if (change.targetKind == ScheduleTargetKind.task)
            change.targetId: change.afterDate,
      };
      for (final change in preview.changes) {
        final taskId = change.targetKind == ScheduleTargetKind.task
            ? change.targetId
            : change.taskId ??
                  (await db
                          .customSelect(
                            'SELECT task_id FROM work_sessions WHERE id=?',
                            variables: [Variable.withString(change.targetId)],
                          )
                          .getSingleOrNull())
                      ?.read<String>('task_id');
        final proposedDay = change.targetKind == ScheduleTargetKind.task
            ? change.afterDate
            : change.afterStartsAt == null
            ? null
            : localDate(change.afterStartsAt!.toLocal());
        if (taskId == null || proposedDay == null) continue;
        final prerequisites = await db
            .customSelect(
              '''
          SELECT p.id,p.status,p.scheduled_date FROM task_dependencies d
          JOIN tasks p ON p.id=d.prerequisite_id WHERE d.task_id=?
        ''',
              variables: [Variable.withString(taskId)],
            )
            .get();
        for (final prerequisite in prerequisites) {
          final prerequisiteId = prerequisite.read<String>('id');
          final prerequisiteDay = proposedTaskDays.containsKey(prerequisiteId)
              ? proposedTaskDays[prerequisiteId]
              : prerequisite.read<String?>('scheduled_date');
          if (prerequisite.read<String>('status') ==
                  TaskStatus.completed.name ||
              (prerequisiteDay != null &&
                  proposedDay.compareTo(prerequisiteDay) > 0)) {
            continue;
          }
          final reviewed = preview.issues.any(
            (issue) =>
                issue.kind == ScheduleIssueKind.dependencyOrder &&
                issue.targetId == change.targetId &&
                issue.relatedId == prerequisiteId,
          );
          if (!reviewed) throw StaleSchedulePreviewException([change.targetId]);
        }
      }

      var now = _taskClock().toUtc();
      for (final change in preview.changes) {
        if (!now.isAfter(change.expectedUpdatedAt)) {
          now = change.expectedUpdatedAt.toUtc().add(
            const Duration(microseconds: 1),
          );
        }
      }
      final history = <ScheduleHistoryChange>[];
      final skippedIds = {
        for (final collision in seriesCollisions)
          if (seriesChoices[collision.movedTaskId] ==
              SeriesCollisionChoice.skipNew)
            collision.movedTaskId,
      };
      for (final change in preview.changes) {
        if (skippedIds.contains(change.targetId)) {
          await db.customUpdate(
            '''UPDATE tasks SET status='cancelled',completed_at=NULL,
              updated_at=? WHERE id=?''',
            variables: [
              Variable.withString(now.toIso8601String()),
              Variable.withString(change.targetId),
            ],
          );
          await db.customUpdate(
            '''UPDATE recurrence_occurrences SET disposition='skipped',
              updated_at=? WHERE task_id=?''',
            variables: [
              Variable.withString(now.toIso8601String()),
              Variable.withString(change.targetId),
            ],
          );
          continue;
        }
        if (change.targetKind == ScheduleTargetKind.task) {
          await db.customUpdate(
            'UPDATE tasks SET scheduled_date=?,updated_at=? WHERE id=?',
            variables: [
              Variable<String>(change.afterDate),
              Variable.withString(now.toIso8601String()),
              Variable.withString(change.targetId),
            ],
          );
        } else if (change.createsSession) {
          await db.customInsert(
            '''
            INSERT INTO work_sessions(id,task_id,starts_at,ends_at,outcome,actual_started_at,created_at,updated_at)
            VALUES(?,?,?,?,'upcoming',NULL,?,?)
          ''',
            variables: [
              Variable.withString(change.targetId),
              Variable.withString(change.taskId!),
              Variable.withString(
                change.afterStartsAt!.toUtc().toIso8601String(),
              ),
              Variable.withString(
                change.afterEndsAt!.toUtc().toIso8601String(),
              ),
              Variable.withString(now.toIso8601String()),
              Variable.withString(now.toIso8601String()),
            ],
          );
        } else if (change.deleteSession) {
          await db.customUpdate(
            'DELETE FROM work_sessions WHERE id=?',
            variables: [Variable.withString(change.targetId)],
          );
        } else {
          await db.customUpdate(
            'UPDATE work_sessions SET starts_at=?,ends_at=?,updated_at=? WHERE id=?',
            variables: [
              Variable.withString(
                change.afterStartsAt!.toUtc().toIso8601String(),
              ),
              Variable.withString(
                change.afterEndsAt!.toUtc().toIso8601String(),
              ),
              Variable.withString(now.toIso8601String()),
              Variable.withString(change.targetId),
            ],
          );
        }
        history.add(
          ScheduleHistoryChange(
            targetKind: change.targetKind,
            targetId: change.targetId,
            beforeDate: change.beforeDate,
            afterDate: change.afterDate,
            beforeStartsAt: change.beforeStartsAt,
            beforeEndsAt: change.beforeEndsAt,
            afterStartsAt: change.afterStartsAt,
            afterEndsAt: change.afterEndsAt,
            beforeUpdatedAt: change.createsSession
                ? null
                : change.expectedUpdatedAt,
            afterUpdatedAt: now,
          ),
        );
      }
      await _recordOperation(
        id: operationId,
        type: preview.operation,
        source: ScheduleChangeSource.smartReschedule,
        scope: preview.scope,
        changes: history,
        revertsOperationId:
            preview.operation == ScheduleOperationType.undo ||
                preview.operation == ScheduleOperationType.restorePrevious ||
                preview.operation == ScheduleOperationType.restoreOriginal
            ? preview.scope.split(':').last
            : null,
      );
      for (final collision in seriesCollisions) {
        await db.customInsert(
          '''INSERT INTO recurrence_collision_history(
            id,operation_id,moved_task_id,existing_task_ids,planned_date,
            choice,created_at) VALUES(?,?,?,?,?,?,?)''',
          variables: [
            Variable.withString(_uuid.v4()),
            Variable.withString(operationId),
            Variable.withString(collision.movedTaskId),
            Variable.withString(jsonEncode(collision.existingTaskIds)),
            Variable.withString(collision.plannedDate),
            Variable.withString(seriesChoices[collision.movedTaskId]!.name),
            Variable.withString(now.toIso8601String()),
          ],
        );
      }
    });
    return operationId;
  }

  bool _scheduleMatches(QueryRow row, ScheduleChange change) {
    if (change.targetKind == ScheduleTargetKind.task) {
      return row.read<String?>('scheduled_date') == change.beforeDate;
    }
    return DateTime.parse(row.read<String>('starts_at')) ==
            change.beforeStartsAt &&
        DateTime.parse(row.read<String>('ends_at')) == change.beforeEndsAt;
  }

  Future<List<SchedulingOperation>> schedulingHistory({int limit = 50}) async {
    final operationRows = await db
        .customSelect(
          'SELECT * FROM scheduling_operations ORDER BY created_at DESC LIMIT ?',
          variables: [Variable.withInt(limit)],
        )
        .get();
    final result = <SchedulingOperation>[];
    for (final operation in operationRows) {
      final id = operation.read<String>('id');
      final rows = await db
          .customSelect(
            'SELECT * FROM scheduling_changes WHERE operation_id=? ORDER BY rowid',
            variables: [Variable.withString(id)],
          )
          .get();
      result.add(
        SchedulingOperation(
          id: id,
          type: ScheduleOperationType.values.byName(
            operation.read<String>('operation_type'),
          ),
          source: ScheduleChangeSource.values.byName(
            operation.read<String>('source'),
          ),
          scope: operation.read<String>('scope'),
          createdAt: DateTime.parse(operation.read<String>('created_at')),
          revertsOperationId: operation.read<String?>('reverts_operation_id'),
          changes: rows.map(_historyChangeFromRow).toList(),
        ),
      );
    }
    return result;
  }

  ScheduleHistoryChange _historyChangeFromRow(QueryRow row) =>
      ScheduleHistoryChange(
        targetKind: ScheduleTargetKind.values.byName(
          row.read<String>('target_kind'),
        ),
        targetId: row.read<String>('target_id'),
        beforeDate: row.read<String?>('before_date'),
        afterDate: row.read<String?>('after_date'),
        beforeStartsAt: _parseNullable(row.read<String?>('before_starts_at')),
        beforeEndsAt: _parseNullable(row.read<String?>('before_ends_at')),
        afterStartsAt: _parseNullable(row.read<String?>('after_starts_at')),
        afterEndsAt: _parseNullable(row.read<String?>('after_ends_at')),
        beforeUpdatedAt: _parseNullable(row.read<String?>('before_updated_at')),
        afterUpdatedAt: _parseNullable(row.read<String?>('after_updated_at')),
      );

  Future<SchedulingPreview> previewRestore(
    String operationId, {
    bool original = false,
    bool undo = false,
  }) async {
    final operations = await schedulingHistory(limit: 500);
    final selected = operations
        .where((item) => item.id == operationId)
        .firstOrNull;
    if (selected == null) throw ArgumentError('Scheduling operation not found');
    final issues = <ScheduleIssue>[];
    final changes = <ScheduleChange>[];
    for (final historical in selected.changes) {
      final current = await _currentSchedule(
        historical.targetKind,
        historical.targetId,
      );
      if (current == null) {
        issues.add(
          ScheduleIssue(
            kind: ScheduleIssueKind.stale,
            severity: ScheduleIssueSeverity.warning,
            targetId: historical.targetId,
            message: 'Item no longer exists and cannot be restored.',
          ),
        );
        continue;
      }
      if (!current.eligible) {
        issues.add(
          ScheduleIssue(
            kind: ScheduleIssueKind.completed,
            severity: ScheduleIssueSeverity.warning,
            targetId: historical.targetId,
            message: 'Completed, started, cancelled, or protected work is preserved.',
          ),
        );
        continue;
      }
      if (!_currentMatchesAfter(current, historical)) {
        issues.add(
          ScheduleIssue(
            kind: ScheduleIssueKind.stale,
            severity: ScheduleIssueSeverity.warning,
            targetId: historical.targetId,
            message: 'Later scheduling changes are protected for this item.',
          ),
        );
        continue;
      }
      var desired = historical;
      if (original) {
        final chronological = operations.reversed
            .expand((item) => item.changes)
            .where(
              (change) =>
                  change.targetKind == historical.targetKind &&
                  change.targetId == historical.targetId,
            );
        if (chronological.isNotEmpty) desired = chronological.first;
      }
      changes.add(
        ScheduleChange(
          targetKind: historical.targetKind,
          targetId: historical.targetId,
          expectedUpdatedAt: current.updatedAt,
          beforeDate: current.date,
          afterDate: desired.beforeDate,
          beforeStartsAt: current.startsAt,
          beforeEndsAt: current.endsAt,
          afterStartsAt: desired.beforeStartsAt,
          afterEndsAt: desired.beforeEndsAt,
          deleteSession:
              historical.targetKind == ScheduleTargetKind.session &&
              desired.beforeStartsAt == null &&
              desired.beforeEndsAt == null,
        ),
      );
    }
    return SchedulingPreview(
      operation: undo
          ? ScheduleOperationType.undo
          : original
          ? ScheduleOperationType.restoreOriginal
          : ScheduleOperationType.restorePrevious,
      scope: '${undo ? 'undo' : 'restore'}:$operationId',
      changes: changes,
      issues: issues,
      createdAt: DateTime.now().toUtc(),
    );
  }

  Future<_CurrentSchedule?> _currentSchedule(
    ScheduleTargetKind kind,
    String id,
  ) async {
    final table = kind == ScheduleTargetKind.task ? 'tasks' : 'work_sessions';
    final row = await db
        .customSelect(
          'SELECT * FROM $table WHERE id=?',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    if (row == null) return null;
    return _CurrentSchedule(
      updatedAt: DateTime.parse(row.read<String>('updated_at')),
      eligible: kind == ScheduleTargetKind.task
          ? row.read<String>('status') != TaskStatus.completed.name &&
                row.read<String>('status') != TaskStatus.cancelled.name &&
                row.read<int>('scheduling_locked') == 0
          : row.read<String>('outcome') != SessionOutcome.completed.name &&
                row.read<String>('outcome') != SessionOutcome.inProgress.name,
      date: kind == ScheduleTargetKind.task
          ? row.read<String?>('scheduled_date')
          : null,
      startsAt: kind == ScheduleTargetKind.session
          ? DateTime.parse(row.read<String>('starts_at'))
          : null,
      endsAt: kind == ScheduleTargetKind.session
          ? DateTime.parse(row.read<String>('ends_at'))
          : null,
    );
  }

  bool _currentMatchesAfter(
    _CurrentSchedule current,
    ScheduleHistoryChange history,
  ) => history.targetKind == ScheduleTargetKind.task
      ? current.date == history.afterDate
      : current.startsAt == history.afterStartsAt &&
            current.endsAt == history.afterEndsAt;

  Future<String> _recordOperation({
    String? id,
    required ScheduleOperationType type,
    required ScheduleChangeSource source,
    required String scope,
    required List<ScheduleHistoryChange> changes,
    String? revertsOperationId,
  }) async {
    final operationId = id ?? _uuid.v4();
    final createdAt = DateTime.now().toUtc().toIso8601String();
    await db.customInsert(
      'INSERT INTO scheduling_operations(id,operation_type,source,scope,created_at,reverts_operation_id) VALUES(?,?,?,?,?,?)',
      variables: [
        Variable.withString(operationId),
        Variable.withString(type.name),
        Variable.withString(source.name),
        Variable.withString(scope),
        Variable.withString(createdAt),
        Variable<String>(revertsOperationId),
      ],
    );
    for (final change in changes) {
      await db.customInsert(
        '''
        INSERT INTO scheduling_changes(
          id,operation_id,target_kind,target_id,before_date,after_date,
          before_starts_at,before_ends_at,after_starts_at,after_ends_at,
          before_updated_at,after_updated_at)
        VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
      ''',
        variables: [
          Variable.withString(_uuid.v4()),
          Variable.withString(operationId),
          Variable.withString(change.targetKind.name),
          Variable.withString(change.targetId),
          Variable<String>(change.beforeDate),
          Variable<String>(change.afterDate),
          Variable<String>(change.beforeStartsAt?.toUtc().toIso8601String()),
          Variable<String>(change.beforeEndsAt?.toUtc().toIso8601String()),
          Variable<String>(change.afterStartsAt?.toUtc().toIso8601String()),
          Variable<String>(change.afterEndsAt?.toUtc().toIso8601String()),
          Variable<String>(change.beforeUpdatedAt?.toUtc().toIso8601String()),
          Variable<String>(change.afterUpdatedAt?.toUtc().toIso8601String()),
        ],
      );
    }
    return operationId;
  }
}

class _CurrentSchedule {
  const _CurrentSchedule({
    required this.updatedAt,
    required this.eligible,
    this.date,
    this.startsAt,
    this.endsAt,
  });
  final DateTime updatedAt;
  final bool eligible;
  final String? date;
  final DateTime? startsAt;
  final DateTime? endsAt;
}
