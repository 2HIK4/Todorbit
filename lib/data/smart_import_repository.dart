part of 'life_repository.dart';

class ImportCalendarContext {
  ImportCalendarContext({
    required Iterable<LifeTask> tasks,
    required Iterable<FixedEvent> events,
    required Iterable<WorkSession> sessions,
    required Map<String, String> sessionTitles,
  }) : tasks = List.unmodifiable(tasks),
       events = List.unmodifiable(events),
       sessions = List.unmodifiable(sessions),
       sessionTitles = Map.unmodifiable(sessionTitles);

  // Recurring task rows are stored occurrences. Reading never materializes
  // additional occurrences. Fixed event series project in the requested range.
  final List<LifeTask> tasks;
  final List<FixedEvent> events;
  final List<WorkSession> sessions;
  final Map<String, String> sessionTitles;
}

typedef ImportCreatedRecord = ({ImportKind kind, String id});

class ImportCommitReceipt {
  ImportCommitReceipt({
    required this.draftId,
    required this.planDigest,
    required this.committedAt,
    required Map<String, ImportCreatedRecord> created,
  }) : created = Map.unmodifiable(created);

  final String draftId;
  final String planDigest;
  final DateTime committedAt;
  final Map<String, ImportCreatedRecord> created;
}

class ImportApplyRejected implements Exception {
  const ImportApplyRejected(this.code, [this.updatedPlan]);
  final String code;
  final ImportPlan? updatedPlan;
}

typedef _ImportInterval = ({
  String id,
  ImportKind kind,
  DateTime start,
  DateTime end,
  bool allDay,
  String title,
  String revision,
});

extension SmartImportRepository on LifeRepository {
  static const _calendarRows = 5000;
  static const _warningPairs = 10000;

  Future<ImportCalendarContext> readImportCalendar(ImportDayRange range) =>
      db.readSyncSnapshot(() => _importCalendar(range, includeTasks: true));

  Future<ImportCalendarContext> _importCalendar(
    ImportDayRange range, {
    required bool includeTasks,
  }) async {
    final first = DateTime.parse(range.first);
    final through = DateTime.parse(range.last);
    final end = DateTime(through.year, through.month, through.day + 1);
    final tasks = includeTasks
        ? await _tasksMatching(
            where: '''AND (t.scheduled_date BETWEEN ? AND ? OR
              t.deadline_date BETWEEN ? AND ?)''',
            variables: [
              for (var i = 0; i < 2; i++) ...[
                Variable.withString(range.first),
                Variable.withString(range.last),
              ],
            ],
            limit: _calendarRows + 1,
          )
        : const <LifeTask>[];
    final events = await eventOccurrences(
      range.first,
      range.last,
      showCancelled: false,
      filterFixedEvents: true,
      maxResults: _calendarRows,
    );
    final candidates = await _sessionsMatching(
      where: '''AND julianday(w.starts_at)<=julianday(?)
        AND julianday(w.ends_at)>=julianday(?)''',
      variables: [
        Variable.withString(end.toUtc().toIso8601String()),
        Variable.withString(first.toUtc().toIso8601String()),
      ],
      limit: _calendarRows + 1,
    );
    if (tasks.length > _calendarRows || candidates.length > _calendarRows) {
      throw const FormatException('Calendar comparison exceeds its limit');
    }
    final sessions = candidates.where(
      (session) =>
          importIntervalsOverlap(session.startsAt, session.endsAt, first, end),
    );
    final ids = sessions.map((session) => session.taskId).toSet().toList();
    final names = <String, String>{};
    for (var offset = 0; offset < ids.length; offset += 250) {
      final part = ids.skip(offset).take(250).toList();
      final labels = await db
          .customSelect(
            'SELECT id,title FROM tasks WHERE id IN (${_importSlots(part.length)})',
            variables: part.map(Variable.withString).toList(),
          )
          .get();
      names.addEntries(
        labels.map(
          (row) => MapEntry(row.read<String>('id'), row.read<String>('title')),
        ),
      );
    }
    return ImportCalendarContext(
      tasks: tasks,
      events: events,
      sessions: sessions,
      sessionTitles: names,
    );
  }

  Future<ImportPlan> reviewImport(ImportContent content) =>
      db.readSyncSnapshot(() => _reviewImport(content));

  Future<ImportPlan> _reviewImport(
    ImportContent content, {
    QueryRow? sync,
  }) async {
    final plan = ImportValidator.plan(content);
    if (!plan.canApply) return plan;
    final selected = plan.included.toList();
    final diagnostics = <ImportDiagnostic>[];
    final capture = sync ?? await _importSyncContext();
    final capturesSync = capture.read<int>('capture_enabled') == 1;
    final evidence = <List<Object?>>[
      [
        'syncBinding',
        capture.readNullable<String>('workspace_id'),
        capture.readNullable<String>('account_id'),
        capture.readNullable<String>('device_id'),
        capturesSync,
      ],
    ];
    if (_importCaptureBlocked(capture)) {
      diagnostics.add(
        const ImportDiagnostic(
          'confirm.sync_reconciliation',
          ImportSeverity.error,
        ),
      );
    }
    void issue(
      String code,
      ImportSeverity severity,
      ImportReviewRow row, {
      String? field,
      String? related,
    }) {
      diagnostics.add(
        ImportDiagnostic(
          code,
          severity,
          row: row.index,
          field: field,
          relatedId: related,
        ),
      );
    }

    final mapped = content.destinations;
    final containers = selected.where(
      (row) =>
          row.kind == ImportKind.category || row.kind == ImportKind.project,
    );
    final liveCategories = await _importContainers(
      'categories',
      containers.where((row) => row.kind == ImportKind.category),
      mapped,
    );
    final liveProjects = await _importContainers(
      'projects',
      containers.where((row) => row.kind == ImportKind.project),
      mapped,
    );
    final newProjectNames = <(bool, String, String)>{};
    for (final row in containers) {
      final isCategory = row.kind == ImportKind.category;
      final live = isCategory ? liveCategories : liveProjects;
      final expectedCategory = mapped[row.text('categoryId')];
      final existing = mapped[row.id];
      if (!isCategory &&
          existing == null &&
          !newProjectNames.add((
            expectedCategory != null,
            expectedCategory ?? row.text('categoryId')!,
            row.title,
          ))) {
        issue(
          'destination.duplicate_name',
          ImportSeverity.error,
          row,
          field: 'title',
        );
      }
      if (existing != null) {
        final match = live
            .where((item) => item.read<String>('id') == existing)
            .firstOrNull;
        if (match == null ||
            match.readNullable<String>('deleted_at') != null ||
            !isCategory &&
                match.read<String>('category_id') != expectedCategory) {
          issue(
            'destination.changed',
            ImportSeverity.error,
            row,
            field: 'destination',
          );
        } else {
          evidence.add([
            'destination',
            row.id,
            existing,
            match.read<String>('updated_at'),
          ]);
        }
      } else if (live.any(
        (item) => isCategory
            ? _sqliteNoCase(item.read<String>('name')) ==
                  _sqliteNoCase(row.title)
            : item.read<String>('category_id') == expectedCategory &&
                  item.read<String>('name') == row.title,
      )) {
        issue(
          'destination.name_taken',
          ImportSeverity.error,
          row,
          field: 'title',
        );
      }
    }

    final titles = selected
        .where((row) => row.kind == ImportKind.task)
        .map((row) => _sqliteNoCase(row.title))
        .toSet();
    if (titles.isNotEmpty) {
      final matched = await _tasksMatching(
        where: 'AND t.title COLLATE NOCASE IN (${_importSlots(titles.length)})',
        variables: titles.map(Variable.withString).toList(),
        limit: _calendarRows + 1,
      );
      final byTitle = <String, List<LifeTask>>{};
      if (matched.length <= _calendarRows) {
        for (final task in matched) {
          byTitle.putIfAbsent(_sqliteNoCase(task.title), () => []).add(task);
        }
      } else {
        diagnostics.add(
          const ImportDiagnostic(
            'duplicate.context_too_dense',
            ImportSeverity.error,
          ),
        );
      }
      for (final row in selected.where((row) => row.kind == ImportKind.task)) {
        final candidates = byTitle[_sqliteNoCase(row.title)];
        if (candidates == null) continue;
        candidates.sort((a, b) => a.id.compareTo(b.id));
        issue(
          'duplicate.existing_title',
          ImportSeverity.warning,
          row,
          field: 'title',
          related: candidates.first.id,
        );
        // Hash the matching set once for each title below.
      }
      for (final key in byTitle.keys.toList()..sort()) {
        evidence.add([
          'taskMatches',
          key,
          for (final task in byTitle[key]!) [task.id, task.revision],
        ]);
      }
    }

    final prior = await db
        .customSelect(
          'SELECT 1 FROM smart_import_receipts WHERE source_digest=? LIMIT 1',
          variables: [Variable.withString(content.sourceDigest)],
        )
        .getSingleOrNull();
    if (prior != null) {
      diagnostics.add(
        const ImportDiagnostic(
          'duplicate.exact_document',
          ImportSeverity.warning,
        ),
      );
      evidence.add(['previousDocument']);
    }

    final timed =
        selected
            .where(
              (row) =>
                  row.kind == ImportKind.event ||
                  row.kind == ImportKind.session,
            )
            .toList()
          ..sort(
            (a, b) => a.instant('startsAt')!.compareTo(b.instant('startsAt')!),
          );
    if (timed.isNotEmpty) {
      final reviewedAt = _taskClock().toUtc();
      for (final row in timed) {
        if (row.kind == ImportKind.session &&
            row.instant('endsAt')!.isBefore(reviewedAt)) {
          issue(
            'session.elapsed',
            ImportSeverity.warning,
            row,
            field: 'endsAt',
          );
          evidence.add(['elapsedSession', row.id]);
        }
      }
      try {
        final last = timed
            .map((row) => row.instant('endsAt')!)
            .reduce((a, b) => a.isAfter(b) ? a : b);
        final range = ImportDayRange(
          localDate(timed.first.instant('startsAt')!.toLocal()),
          localDate(last.subtract(const Duration(microseconds: 1)).toLocal()),
        );
        final calendar = await _importCalendar(range, includeTasks: false);
        _importOverlaps(timed, calendar, selected, diagnostics, evidence);
      } on FormatException {
        diagnostics.add(
          const ImportDiagnostic(
            'calendar.context_limit',
            ImportSeverity.error,
          ),
        );
      }
    }
    return plan.withContext(
      diagnostics,
      importDigest(evidence),
      capturesSync: capturesSync,
    );
  }

  Future<QueryRow> _importSyncContext() => db.customSelect('''
    SELECT workspace_id,account_id,device_id,capture_enabled,
           restore_quarantined,applying_remote,suspended_for_restore
    FROM sync_capture_context WHERE id=1
  ''').getSingle();

  static bool _importCaptureBlocked(QueryRow sync) =>
      sync.read<int>('applying_remote') != 0 ||
      sync.readNullable<String>('workspace_id') != null &&
          (sync.read<int>('capture_enabled') == 0 ||
              sync.read<int>('restore_quarantined') != 0 ||
              sync.read<int>('suspended_for_restore') != 0);

  Future<List<QueryRow>> _importContainers(
    String table,
    Iterable<ImportReviewRow> rows,
    Map<String, String> mapped,
  ) async {
    final titles = rows
        .where((row) => !mapped.containsKey(row.id))
        .map((row) => row.title)
        .toSet();
    final ids = rows.map((row) => mapped[row.id]).nonNulls.toSet();
    if (titles.isEmpty && ids.isEmpty) return [];
    return db
        .customSelect(
          'SELECT * FROM $table WHERE ${[if (titles.isNotEmpty) 'name IN (${_importSlots(titles.length)})', if (ids.isNotEmpty) 'id IN (${_importSlots(ids.length)})'].join(' OR ')}',
          variables: [...titles, ...ids].map(Variable.withString).toList(),
        )
        .get();
  }

  static String _importSlots(int length) => List.filled(length, '?').join(',');

  static String _sqliteNoCase(String text) => text.replaceAllMapped(
    RegExp('[A-Z]'),
    (match) => match[0]!.toLowerCase(),
  );

  static void _importOverlaps(
    List<ImportReviewRow> draft,
    ImportCalendarContext context,
    List<ImportReviewRow> selected,
    List<ImportDiagnostic> diagnostics,
    List<List<Object?>> evidence,
  ) {
    final taskTitles = {
      for (final row in selected)
        if (row.kind == ImportKind.task) row.id: row.title,
    };
    final existing =
        <_ImportInterval>[
          for (final event in context.events)
            (
              id: event.nominalDate == null
                  ? event.id
                  : '${event.id}/${event.nominalDate}',
              kind: ImportKind.event,
              start: event.startsAt,
              end: event.endsAt,
              allDay: event.allDay,
              title: event.title,
              revision: event.updatedAt.toIso8601String(),
            ),
          for (final session in context.sessions)
            if (session.outcome == SessionOutcome.upcoming ||
                session.outcome == SessionOutcome.inProgress)
              (
                id: session.id,
                kind: ImportKind.session,
                start: session.startsAt,
                end: session.endsAt,
                allDay: false,
                title: context.sessionTitles[session.taskId] ?? '',
                revision: session.updatedAt.toIso8601String(),
              ),
        ]..sort((a, b) {
          final byTime = a.start.compareTo(b.start);
          return byTime == 0 ? a.id.compareTo(b.id) : byTime;
        });
    final active = <_ImportInterval>[];
    ImportReviewRow? longestOpen;
    var cursor = 0;
    var pairs = 0;
    for (final (index, row) in draft.indexed) {
      final start = row.instant('startsAt')!;
      final end = row.instant('endsAt')!;
      active.removeWhere((item) => !item.end.isAfter(start));
      while (cursor < existing.length && existing[cursor].start.isBefore(end)) {
        final next = existing[cursor++];
        if (next.end.isAfter(start)) active.add(next);
      }
      String? firstTimed;
      String? firstAllDay;
      String? duplicate;
      final matches = <Object?>[];
      final title = row.kind == ImportKind.session
          ? taskTitles[row.text('taskId')] ?? ''
          : row.title;
      for (final item in active) {
        if (++pairs > _warningPairs) {
          throw const FormatException('Calendar comparison exceeds its limit');
        }
        if (!importIntervalsOverlap(start, end, item.start, item.end)) continue;
        if (item.allDay) {
          firstAllDay ??= item.id;
        } else {
          firstTimed ??= item.id;
        }
        if (row.kind == item.kind &&
            _sqliteNoCase(title) == _sqliteNoCase(item.title) &&
            start.isAtSameMomentAs(item.start) &&
            end.isAtSameMomentAs(item.end)) {
          duplicate ??= item.id;
        }
        matches.add([
          item.id,
          item.kind.name,
          item.start.microsecondsSinceEpoch,
          item.end.microsecondsSinceEpoch,
          item.revision,
          item.allDay,
          item.title,
        ]);
      }
      final warnings = {
        'calendar.overlap_existing': firstTimed,
        'calendar.overlap_all_day': firstAllDay,
        'duplicate.existing_interval': duplicate,
      };
      for (final warning in warnings.entries) {
        if (warning.value != null) {
          diagnostics.add(
            ImportDiagnostic(
              warning.key,
              ImportSeverity.warning,
              row: row.index,
              relatedId: warning.value,
            ),
          );
        }
      }
      if (matches.isNotEmpty) evidence.add(['calendar', row.id, matches]);
      final next = index + 1 < draft.length ? draft[index + 1] : null;
      final previous = longestOpen;
      final neighbour =
          previous != null && previous.instant('endsAt')!.isAfter(start)
          ? previous
          : next != null && next.instant('startsAt')!.isBefore(end)
          ? next
          : null;
      if (neighbour != null) {
        diagnostics.add(
          ImportDiagnostic(
            'calendar.overlap_proposed',
            ImportSeverity.warning,
            row: row.index,
            relatedId: neighbour.id,
          ),
        );
      }
      if (previous == null || end.isAfter(previous.instant('endsAt')!)) {
        longestOpen = row;
      }
    }
  }

  Future<ImportCommitReceipt?> readImportReceipt(String draftId) async {
    final row = await db
        .customSelect(
          'SELECT plan_digest,committed_at,created_json FROM smart_import_receipts WHERE draft_id=?',
          variables: [Variable.withString(draftId)],
        )
        .getSingleOrNull();
    if (row == null) return null;
    final created =
        jsonDecode(row.read<String>('created_json')) as Map<String, dynamic>;
    return ImportCommitReceipt(
      draftId: draftId,
      planDigest: row.read<String>('plan_digest'),
      committedAt: DateTime.parse(row.read<String>('committed_at')),
      created: {
        for (final entry in created.entries)
          entry.key: (
            kind: ImportKind.values.byName(entry.value[0] as String),
            id: entry.value[1] as String,
          ),
      },
    );
  }

  /// This boundary recomputes the plan under the SQLite writer lock and uses
  /// only repository create helpers for normal portable records.
  Future<({ImportCommitReceipt receipt, bool replayed})> commitConfirmedImport(
    String draftId,
    String reviewedDigest,
    ImportContent content, {
    void Function()? requireAccess,
  }) {
    if (!ImportValidator.idPattern.hasMatch(draftId) ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(reviewedDigest)) {
      throw const ImportApplyRejected('confirm.invalid_identity');
    }
    return db.transactionWithCommitGuard(() async {
      requireAccess?.call();
      final prior = await readImportReceipt(draftId);
      if (prior != null) {
        if (prior.planDigest != reviewedDigest) {
          throw const ImportApplyRejected('confirm.draft_already_applied');
        }
        return (receipt: prior, replayed: true);
      }
      final sync = await _importSyncContext();
      if (_importCaptureBlocked(sync)) {
        throw const ImportApplyRejected('confirm.sync_reconciliation');
      }
      final plan = await _reviewImport(content, sync: sync);
      if (!plan.canApply || plan.digest != reviewedDigest) {
        throw ImportApplyRejected('confirm.stale_or_invalid', plan);
      }
      requireAccess?.call();
      final created = await _createImportedRows(plan);
      requireAccess?.call();
      final stamp = DateTime.now().toUtc();
      await db.customStatement(
        '''
        INSERT INTO smart_import_receipts(draft_id,plan_digest,source_digest,committed_at,created_json)
        VALUES(?,?,?,?,?)
      ''',
        [
          draftId,
          reviewedDigest,
          content.sourceDigest,
          stamp.toIso8601String(),
          jsonEncode({
            for (final entry in created.entries)
              entry.key: [entry.value.kind.name, entry.value.id],
          }),
        ],
      );
      return (
        receipt: ImportCommitReceipt(
          draftId: draftId,
          planDigest: reviewedDigest,
          committedAt: stamp,
          created: created,
        ),
        replayed: false,
      );
    }, requireAccess);
  }

  Future<Map<String, ImportCreatedRecord>> _createImportedRows(
    ImportPlan plan,
  ) async {
    final resolved = Map.of(plan.content.destinations);
    final byId = {for (final row in plan.included) row.id: row};
    final created = <String, ImportCreatedRecord>{};
    void record(ImportReviewRow row, String id) {
      resolved[row.id] = id;
      created[row.id] = (kind: row.kind, id: id);
    }

    String? category(ImportReviewRow row) {
      final projectId = row.text('projectId');
      final localId =
          row.text('categoryId') ??
          (projectId == null ? null : byId[projectId]!.text('categoryId'));
      return resolved[localId];
    }

    for (final kind in ImportKind.values) {
      for (final row in plan.included.where((row) => row.kind == kind)) {
        if (resolved.containsKey(row.id)) continue;
        final id = switch (kind) {
          ImportKind.category => (await addCategory(row.title)).id,
          ImportKind.project => (await addProject(
            resolved[row.text('categoryId')]!,
            row.title,
          )).id,
          ImportKind.task => await _insertTask(
            TaskDraft(
              title: row.title,
              notes: row.text('notes')!,
              status: TaskStatus.values.byName(row.text('status')!),
              priority: row.fields['priority'] as int,
              categoryId: category(row),
              projectId: resolved[row.text('projectId')],
              scheduledDate: row.text('scheduledDay'),
              deadlineDate: row.text('deadline'),
              plannedDurationMinutes: row.fields['estimateMinutes'] as int?,
              remainingWorkMinutes: row.fields['remainingMinutes'] as int?,
              schedulingLocked: row.fields['schedulingLocked'] as bool,
            ),
          ),
          ImportKind.checklist => (await addChecklistGroup(
            resolved[row.text('taskId')]!,
            row.title,
          )).id,
          ImportKind.checklistItem =>
            await TaskCompositionRepository(this)._insertChecklistItem(
              resolved[row.text('taskId')]!,
              row.title,
              groupId: resolved[row.text('groupId')],
              done: row.fields['done'] as bool,
            ),
          ImportKind.event => await _insertEvent(
            EventDraft(
              title: row.title,
              notes: row.text('notes')!,
              location: row.text('location')!,
              startsAt: row.instant('startsAt')!,
              endsAt: row.instant('endsAt')!,
              categoryId: category(row),
              projectId: resolved[row.text('projectId')],
            ),
          ),
          ImportKind.session => await _insertSession(
            SessionDraft(
              taskId: resolved[row.text('taskId')]!,
              startsAt: row.instant('startsAt')!,
              endsAt: row.instant('endsAt')!,
            ),
          ),
        };
        record(row, id);
      }
    }
    final now = DateTime.now().toUtc().toIso8601String();
    for (final row in plan.included.where(
      (row) => row.kind == ImportKind.task,
    )) {
      final child = resolved[row.id]!;
      if (row.text('parentId') case final String parent) {
        // Both rows were just created in this transaction, as in the existing
        // composition create flow. The graph validator enforces one level.
        await TaskCompositionRepository(this)
            ._insertParentLink(child, resolved[parent]!);
      }
      for (final prerequisite in row.dependencies) {
        await _insertPrerequisite(child, resolved[prerequisite]!, now);
      }
    }
    return created;
  }
}
