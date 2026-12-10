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

typedef ImportCreatedRecord = ({
  ImportKind kind,
  String id,
  String? title,
  String? initialRevision,
});

class ImportCommitReceipt {
  ImportCommitReceipt({
    required this.draftId,
    required this.planDigest,
    required this.committedAt,
    required Map<String, ImportCreatedRecord> created,
    this.title,
    this.protocolVersion = 1,
    this.sourceName,
    this.rolledBackAt,
  }) : created = Map.unmodifiable(created);

  final String draftId;
  final String planDigest;
  final DateTime committedAt;
  final Map<String, ImportCreatedRecord> created;
  final String? title;
  final int protocolVersion;
  final String? sourceName;
  final DateTime? rolledBackAt;
}

enum ImportRollbackState {
  exactMatch,
  modified,
  completed,
  ambiguous,
  alreadyRemoved,
  conflict,
}

class ImportRollbackCandidate {
  const ImportRollbackCandidate({
    required this.localId,
    required this.kind,
    required this.title,
    required this.state,
    this.dbId,
    this.candidateIds = const [],
    this.expectedRevision,
    this.reason,
  });

  final String localId;
  final ImportKind kind;
  final String title;
  final ImportRollbackState state;
  final String? dbId;
  final List<String> candidateIds;
  final String? expectedRevision;
  final String? reason;

  bool get protected =>
      state == ImportRollbackState.modified ||
      state == ImportRollbackState.completed ||
      state == ImportRollbackState.ambiguous ||
      state == ImportRollbackState.conflict;

  bool get removable =>
      dbId != null &&
      state != ImportRollbackState.alreadyRemoved &&
      state != ImportRollbackState.ambiguous &&
      state != ImportRollbackState.conflict;
}

class ImportRollbackPreview {
  const ImportRollbackPreview({
    required this.sourceDigest,
    required this.title,
    required this.fromReceipt,
    required this.items,
    this.draftId,
    this.unmatchedCount = 0,
  });

  final String? draftId;
  final String sourceDigest;
  final String title;
  final bool fromReceipt;
  final List<ImportRollbackCandidate> items;
  final int unmatchedCount;

  int get exactCount =>
      items.where((i) => i.state == ImportRollbackState.exactMatch).length;
  int get modifiedCount =>
      items.where((i) => i.state == ImportRollbackState.modified).length;
  int get completedCount =>
      items.where((i) => i.state == ImportRollbackState.completed).length;
  int get ambiguousCount =>
      items.where((i) => i.state == ImportRollbackState.ambiguous).length;
  int get conflictCount =>
      items.where((i) => i.state == ImportRollbackState.conflict).length;
}

class ImportHistoryEntry {
  const ImportHistoryEntry({
    required this.draftId,
    required this.sourceDigest,
    required this.planDigest,
    required this.committedAt,
    required this.title,
    required this.protocolVersion,
    required this.totalItems,
    required this.activeItems,
    this.sourceName,
    this.rolledBackAt,
  });

  final String draftId;
  final String sourceDigest;
  final String planDigest;
  final DateTime committedAt;
  final String title;
  final int protocolVersion;
  final int totalItems;
  final int activeItems;
  final String? sourceName;
  final DateTime? rolledBackAt;
}

class ImportRollbackResult {
  const ImportRollbackResult({
    required this.removedCount,
    required this.skippedCount,
    required this.protectedSkippedCount,
    required this.removedByKind,
  });

  final int removedCount;
  final int skippedCount;
  final int protectedSkippedCount;
  final Map<ImportKind, int> removedByKind;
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
  static const _calendarRows = 20000;
  static const _warningPairs = 50000;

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
        .toSet()
        .toList();
    if (titles.isNotEmpty) {
      final matched = <LifeTask>[];
      var contextTooDense = false;
      for (var offset = 0; offset < titles.length; offset += 250) {
        final chunk = titles.skip(offset).take(250).toList();
        final part = await _tasksMatching(
          where:
              'AND t.title COLLATE NOCASE IN (${_importSlots(chunk.length)})',
          variables: chunk.map(Variable.withString).toList(),
          limit: _calendarRows + 1,
        );
        matched.addAll(part);
        if (matched.length > _calendarRows) {
          contextTooDense = true;
          break;
        }
      }
      final byTitle = <String, List<LifeTask>>{};
      if (!contextTooDense) {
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

  ImportCommitReceipt _decodeReceiptRow(String draftId, QueryRow row) {
    final raw =
        jsonDecode(row.read<String>('created_json')) as Map<String, dynamic>;
    String? title;
    var protocolVersion = 1;
    String? sourceName;
    DateTime? rolledBackAt;
    final Map<String, dynamic> itemsMap;
    if (raw.containsKey('_meta') && raw.containsKey('items')) {
      final meta = (raw['_meta'] as Map).cast<String, dynamic>();
      title = meta['title'] as String?;
      protocolVersion = meta['version'] as int? ?? 1;
      sourceName = meta['sourceName'] as String?;
      final rb = meta['rolledBackAt'] as String?;
      rolledBackAt = rb == null ? null : DateTime.tryParse(rb);
      itemsMap = (raw['items'] as Map).cast<String, dynamic>();
    } else {
      itemsMap = raw;
    }
    return ImportCommitReceipt(
      draftId: draftId,
      planDigest: row.read<String>('plan_digest'),
      committedAt: DateTime.parse(row.read<String>('committed_at')),
      title: title,
      protocolVersion: protocolVersion,
      sourceName: sourceName,
      rolledBackAt: rolledBackAt,
      created: {
        for (final entry in itemsMap.entries)
          if (entry.value is List)
            entry.key: (
              kind: ImportKind.values.byName(
                (entry.value as List)[0] as String,
              ),
              id: (entry.value as List)[1] as String,
              title: null,
              initialRevision: null,
            )
          else if (entry.value is Map)
            entry.key: (
              kind: ImportKind.values.byName(
                (entry.value as Map)['kind'] as String,
              ),
              id: (entry.value as Map)['id'] as String,
              title: (entry.value as Map)['title'] as String?,
              initialRevision: (entry.value as Map)['revision'] as String?,
            ),
      },
    );
  }

  Future<ImportCommitReceipt?> readImportReceipt(String draftId) async {
    final row = await db
        .customSelect(
          'SELECT plan_digest,committed_at,created_json FROM smart_import_receipts WHERE draft_id=?',
          variables: [Variable.withString(draftId)],
        )
        .getSingleOrNull();
    if (row == null) return null;
    return _decodeReceiptRow(draftId, row);
  }

  Future<List<ImportHistoryEntry>>
  listImportHistory() => db.readSyncSnapshot(() async {
    final rows = await db
        .customSelect(
          'SELECT draft_id,plan_digest,source_digest,committed_at,created_json '
          'FROM smart_import_receipts ORDER BY committed_at DESC',
        )
        .get();
    final out = <ImportHistoryEntry>[];
    for (final row in rows) {
      final draftId = row.read<String>('draft_id');
      final receipt = _decodeReceiptRow(draftId, row);
      var active = 0;
      for (final item in receipt.created.values) {
        if (await _isImportedRecordActive(item.kind, item.id)) {
          active++;
        }
      }
      out.add(
        ImportHistoryEntry(
          draftId: draftId,
          sourceDigest: row.read<String>('source_digest'),
          planDigest: receipt.planDigest,
          committedAt: receipt.committedAt,
          title: receipt.title ?? 'Smart Import ($draftId)',
          protocolVersion: receipt.protocolVersion,
          totalItems: receipt.created.length,
          activeItems: active,
          sourceName: receipt.sourceName,
          rolledBackAt: receipt.rolledBackAt,
        ),
      );
    }
    return out;
  });

  Future<bool> _isImportedRecordActive(ImportKind kind, String id) async {
    final table = switch (kind) {
      ImportKind.category => 'categories',
      ImportKind.project => 'projects',
      ImportKind.task => 'tasks',
      ImportKind.event => 'fixed_events',
      ImportKind.session => 'work_sessions',
      ImportKind.checklist => 'task_checklist_groups',
      ImportKind.checklistItem => 'task_checklist',
    };
    final hasDeletedAt =
        kind != ImportKind.checklist && kind != ImportKind.checklistItem;
    final where = hasDeletedAt ? 'id=? AND deleted_at IS NULL' : 'id=?';
    final row = await db
        .customSelect(
          'SELECT 1 FROM $table WHERE $where LIMIT 1',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    return row != null;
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
      final encodedCreated = jsonEncode({
        '_meta': {
          'title': content.document.title,
          'version': content.document.protocolVersion,
          if (content.document.sourceName != null)
            'sourceName': content.document.sourceName,
        },
        'items': {
          for (final entry in created.entries)
            entry.key: {
              'kind': entry.value.kind.name,
              'id': entry.value.id,
              if (entry.value.title != null) 'title': entry.value.title,
              if (entry.value.initialRevision != null)
                'revision': entry.value.initialRevision,
            },
        },
      });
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
          encodedCreated,
        ],
      );
      return (
        receipt: ImportCommitReceipt(
          draftId: draftId,
          planDigest: reviewedDigest,
          committedAt: stamp,
          title: content.document.title,
          protocolVersion: content.document.protocolVersion,
          sourceName: content.document.sourceName,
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
    void record(ImportReviewRow row, String id, {String? revision}) {
      resolved[row.id] = id;
      created[row.id] = (
        kind: row.kind,
        id: id,
        title: row.kind == ImportKind.session
            ? (byId[row.text('taskId')]?.title ?? 'Session')
            : row.title,
        initialRevision: revision,
      );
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
        String? initialRevision;
        final String id;
        switch (kind) {
          case ImportKind.category:
            final cat = await addCategory(row.title);
            id = cat.id;
            if (row.text('icon') case final String icon) {
              await setEntityIcon('category', id, icon);
            }
            final revRow = await db
                .customSelect(
                  'SELECT updated_at FROM categories WHERE id=?',
                  variables: [Variable.withString(id)],
                )
                .getSingle();
            initialRevision = revRow.read<String>('updated_at');
          case ImportKind.project:
            final proj = await addProject(
              resolved[row.text('categoryId')]!,
              row.title,
            );
            id = proj.id;
            if (row.text('icon') case final String icon) {
              await setEntityIcon('project', id, icon);
            }
            final revRow = await db
                .customSelect(
                  'SELECT updated_at FROM projects WHERE id=?',
                  variables: [Variable.withString(id)],
                )
                .getSingle();
            initialRevision = revRow.read<String>('updated_at');
          case ImportKind.task:
            final reminderMins = row.fields['reminderMinutes'] as int?;
            final taskDraft = TaskDraft(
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
              notification: reminderMins != null && reminderMins <= 10080
                  ? TaskNotification(
                      mode: 'session',
                      minutesBefore: reminderMins,
                    )
                  : null,
            );
            if (row.fields['recurrence'] case final Map<String, Object?> rec) {
              final rule = RecurrenceRule(
                kind: RecurrenceKind.values.byName(rec['kind'] as String),
                startDate: row.text('scheduledDay')!,
                interval: rec['interval'] as int? ?? 1,
                weekdays: ((rec['weekdays'] as List?)?.cast<int>() ?? const [])
                    .toSet(),
                endDate: rec['endDate'] as String?,
                maxOccurrences: rec['maxOccurrences'] as int?,
              );
              final createdTask = await addRecurringTask(taskDraft, rule);
              id = createdTask.id;
              initialRevision = createdTask.revision;
            } else {
              id = await _insertTask(taskDraft);
              final revRow = await db
                  .customSelect(
                    'SELECT updated_at FROM tasks WHERE id=?',
                    variables: [Variable.withString(id)],
                  )
                  .getSingle();
              initialRevision = revRow.read<String>('updated_at');
            }
            if (row.text('icon') case final String icon) {
              await setEntityIcon('task', id, icon);
            }
            if (row.fields['resources'] case final List resources) {
              for (final item in resources) {
                final map = (item as Map).cast<String, String>();
                await addExternalResource(
                  id,
                  TaskResourceKind.url,
                  map['url']!,
                  label: map['title']!,
                );
              }
            }
          case ImportKind.checklist:
            final group = await addChecklistGroup(
              resolved[row.text('taskId')]!,
              row.title,
            );
            id = group.id;
            initialRevision = group.updatedAt.toUtc().toIso8601String();
          case ImportKind.checklistItem:
            id = await TaskCompositionRepository(this)._insertChecklistItem(
              resolved[row.text('taskId')]!,
              row.title,
              groupId: resolved[row.text('groupId')],
              done: row.fields['done'] as bool,
            );
            final revRow = await db
                .customSelect(
                  'SELECT updated_at FROM task_checklist WHERE id=?',
                  variables: [Variable.withString(id)],
                )
                .getSingle();
            initialRevision = revRow.read<String>('updated_at');
          case ImportKind.event:
            EventRepeat? repeat;
            if (row.fields['recurrence'] case final Map<String, Object?> rec) {
              final kindName = rec['kind'] as String;
              repeat = EventRepeat(
                kind: EventRepeatKind.values.byName(kindName),
                interval: rec['interval'] as int? ?? 1,
                weekdays: ((rec['weekdays'] as List?)?.cast<int>() ?? const [])
                    .toSet(),
                untilDate: rec['endDate'] as String?,
              );
            }
            id = await _insertEvent(
              EventDraft(
                title: row.title,
                notes: row.text('notes')!,
                location: row.text('location')!,
                startsAt: row.instant('startsAt')!,
                endsAt: row.instant('endsAt')!,
                allDay: row.fields['allDay'] as bool? ?? false,
                colorValue: row.fields['color'] as int?,
                iconName: row.text('icon'),
                reminderMinutes: row.fields['reminderMinutes'] as int?,
                repeat: repeat,
                categoryId: category(row),
                projectId: resolved[row.text('projectId')],
              ),
            );
            final revRow = await db
                .customSelect(
                  'SELECT updated_at FROM fixed_events WHERE id=?',
                  variables: [Variable.withString(id)],
                )
                .getSingle();
            initialRevision = revRow.read<String>('updated_at');
          case ImportKind.session:
            id = await _insertSession(
              SessionDraft(
                taskId: resolved[row.text('taskId')]!,
                startsAt: row.instant('startsAt')!,
                endsAt: row.instant('endsAt')!,
              ),
            );
            final revRow = await db
                .customSelect(
                  'SELECT updated_at FROM work_sessions WHERE id=?',
                  variables: [Variable.withString(id)],
                )
                .getSingle();
            initialRevision = revRow.read<String>('updated_at');
        }
        record(row, id, revision: initialRevision);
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

  Future<ImportRollbackPreview> previewImportRollback(
    String draftId, {
    Set<String>? selectedLocalIds,
  }) => db.readSyncSnapshot(() async {
    final receipt = await readImportReceipt(draftId);
    if (receipt == null) {
      throw const ImportApplyRejected('rollback.receipt_not_found');
    }
    final row = await db
        .customSelect(
          'SELECT source_digest FROM smart_import_receipts WHERE draft_id=?',
          variables: [Variable.withString(draftId)],
        )
        .getSingle();
    final items = <ImportRollbackCandidate>[];
    for (final entry in receipt.created.entries) {
      if (selectedLocalIds != null && !selectedLocalIds.contains(entry.key)) {
        continue;
      }
      items.add(await _inspectImportedCandidate(entry.key, entry.value));
    }
    return ImportRollbackPreview(
      draftId: draftId,
      sourceDigest: row.read<String>('source_digest'),
      title: receipt.title ?? 'Smart Import ($draftId)',
      fromReceipt: true,
      items: items,
    );
  });

  Future<ImportRollbackCandidate> _inspectImportedCandidate(
    String localId,
    ImportCreatedRecord rec,
  ) async {
    final kind = rec.kind;
    final id = rec.id;
    switch (kind) {
      case ImportKind.task:
        final row = await db
            .customSelect(
              'SELECT title,status,updated_at,deleted_at FROM tasks WHERE id=?',
              variables: [Variable.withString(id)],
            )
            .getSingleOrNull();
        if (row == null || row.readNullable<String>('deleted_at') != null) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: rec.title ?? id,
            state: ImportRollbackState.alreadyRemoved,
            dbId: id,
          );
        }
        final activeTimer = await db
            .customSelect(
              "SELECT 1 FROM work_sessions WHERE task_id=? AND outcome='inProgress' AND deleted_at IS NULL LIMIT 1",
              variables: [Variable.withString(id)],
            )
            .getSingleOrNull();
        if (activeTimer != null) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: row.read<String>('title'),
            state: ImportRollbackState.conflict,
            dbId: id,
            expectedRevision: row.read<String>('updated_at'),
            reason: 'Task has an active running timer',
          );
        }
        final status = row.read<String>('status');
        final rev = row.read<String>('updated_at');
        if (status == TaskStatus.completed.name ||
            status == TaskStatus.cancelled.name) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: row.read<String>('title'),
            state: ImportRollbackState.completed,
            dbId: id,
            expectedRevision: rev,
            reason: 'Task was $status after import',
          );
        }
        if (rec.initialRevision != null && rev != rec.initialRevision) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: row.read<String>('title'),
            state: ImportRollbackState.modified,
            dbId: id,
            expectedRevision: rev,
            reason: 'Task was modified after import',
          );
        }
        return ImportRollbackCandidate(
          localId: localId,
          kind: kind,
          title: row.read<String>('title'),
          state: ImportRollbackState.exactMatch,
          dbId: id,
          expectedRevision: rev,
        );
      case ImportKind.event:
        final row = await db
            .customSelect(
              'SELECT title,updated_at,deleted_at FROM fixed_events WHERE id=?',
              variables: [Variable.withString(id)],
            )
            .getSingleOrNull();
        if (row == null || row.readNullable<String>('deleted_at') != null) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: rec.title ?? id,
            state: ImportRollbackState.alreadyRemoved,
            dbId: id,
          );
        }
        final rev = row.read<String>('updated_at');
        final modified =
            rec.initialRevision != null && rev != rec.initialRevision;
        return ImportRollbackCandidate(
          localId: localId,
          kind: kind,
          title: row.read<String>('title'),
          state: modified
              ? ImportRollbackState.modified
              : ImportRollbackState.exactMatch,
          dbId: id,
          expectedRevision: rev,
          reason: modified ? 'Event was modified after import' : null,
        );
      case ImportKind.session:
        final row = await db
            .customSelect(
              'SELECT outcome,updated_at,deleted_at FROM work_sessions WHERE id=?',
              variables: [Variable.withString(id)],
            )
            .getSingleOrNull();
        if (row == null || row.readNullable<String>('deleted_at') != null) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: rec.title ?? 'Session',
            state: ImportRollbackState.alreadyRemoved,
            dbId: id,
          );
        }
        final outcome = row.read<String>('outcome');
        final rev = row.read<String>('updated_at');
        if (outcome == SessionOutcome.inProgress.name) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: rec.title ?? 'Session',
            state: ImportRollbackState.conflict,
            dbId: id,
            expectedRevision: rev,
            reason: 'Session is currently running',
          );
        }
        final modified =
            rec.initialRevision != null && rev != rec.initialRevision;
        return ImportRollbackCandidate(
          localId: localId,
          kind: kind,
          title: rec.title ?? 'Session',
          state: modified
              ? ImportRollbackState.modified
              : ImportRollbackState.exactMatch,
          dbId: id,
          expectedRevision: rev,
          reason: modified ? 'Session was modified after import' : null,
        );
      case ImportKind.category:
      case ImportKind.project:
      case ImportKind.checklist:
      case ImportKind.checklistItem:
        final table = switch (kind) {
          ImportKind.category => 'categories',
          ImportKind.project => 'projects',
          ImportKind.checklist => 'task_checklist_groups',
          ImportKind.checklistItem => 'task_checklist',
          _ => throw StateError('Unreachable'),
        };
        final nameCol =
            (kind == ImportKind.category || kind == ImportKind.project)
            ? 'name'
            : 'title';
        final hasDeletedAt =
            kind == ImportKind.category || kind == ImportKind.project;
        final row = await db
            .customSelect(
              'SELECT $nameCol AS label, updated_at'
              '${hasDeletedAt ? ', deleted_at' : ''} FROM $table WHERE id=?',
              variables: [Variable.withString(id)],
            )
            .getSingleOrNull();
        if (row == null ||
            (hasDeletedAt && row.readNullable<String>('deleted_at') != null)) {
          return ImportRollbackCandidate(
            localId: localId,
            kind: kind,
            title: rec.title ?? id,
            state: ImportRollbackState.alreadyRemoved,
            dbId: id,
          );
        }
        final rev = row.read<String>('updated_at');
        final modified =
            rec.initialRevision != null && rev != rec.initialRevision;
        return ImportRollbackCandidate(
          localId: localId,
          kind: kind,
          title: row.read<String>('label'),
          state: modified
              ? ImportRollbackState.modified
              : ImportRollbackState.exactMatch,
          dbId: id,
          expectedRevision: rev,
          reason: modified ? 'Record was modified after import' : null,
        );
    }
  }

  Future<ImportRollbackPreview> previewRemoveImportByFile(
    ImportDocument document,
  ) => db.readSyncSnapshot(() async {
    final content = ImportContent(document);
    final receiptRow = await db
        .customSelect(
          'SELECT draft_id FROM smart_import_receipts WHERE source_digest=? ORDER BY committed_at DESC LIMIT 1',
          variables: [Variable.withString(content.sourceDigest)],
        )
        .getSingleOrNull();
    if (receiptRow != null) {
      return previewImportRollback(receiptRow.read<String>('draft_id'));
    }

    // Legacy file recovery without receipt: require conservative multi-field
    // matching; never remove unrelated tasks solely by matching title.
    final plan = ImportValidator.plan(content);
    final items = <ImportRollbackCandidate>[];
    var unmatched = 0;
    for (final row in plan.rows) {
      if (row.kind == ImportKind.task) {
        final title = (row.fields['title'] as String? ?? '').trim();
        final notes = row.fields['notes'] as String? ?? '';
        final scheduled = row.fields['scheduledDay'] as String?;
        final deadline = row.fields['deadline'] as String?;
        final estimate = row.fields['estimateMinutes'] as int?;
        final hasDistinguishingAttrs =
            notes.isNotEmpty ||
            scheduled != null ||
            deadline != null ||
            estimate != null;
        final matches = await db
            .customSelect(
              'SELECT id,title,notes,status,scheduled_date,deadline_date,planned_duration_minutes,updated_at '
              'FROM tasks WHERE title=? AND deleted_at IS NULL',
              variables: [Variable.withString(title)],
            )
            .get();
        final structural = matches.where((m) {
          if (notes.isNotEmpty && m.read<String>('notes') != notes) {
            return false;
          }
          if (scheduled != null &&
              m.readNullable<String>('scheduled_date') != scheduled) {
            return false;
          }
          if (deadline != null &&
              m.readNullable<String>('deadline_date') != deadline) {
            return false;
          }
          if (estimate != null &&
              m.readNullable<int>('planned_duration_minutes') != estimate) {
            return false;
          }
          return true;
        }).toList();
        if (structural.isEmpty) {
          unmatched++;
          continue;
        }
        if (structural.length > 1 || !hasDistinguishingAttrs) {
          items.add(
            ImportRollbackCandidate(
              localId: row.id,
              kind: row.kind,
              title: title,
              state: ImportRollbackState.ambiguous,
              candidateIds: [for (final s in structural) s.read<String>('id')],
              reason: structural.length > 1
                  ? 'Multiple matching tasks found (${structural.length})'
                  : 'Title-only match without distinguishing fields is protected',
            ),
          );
          continue;
        }
        final match = structural.single;
        final status = match.read<String>('status');
        final isClosed =
            status == TaskStatus.completed.name ||
            status == TaskStatus.cancelled.name;
        items.add(
          ImportRollbackCandidate(
            localId: row.id,
            kind: row.kind,
            title: title,
            state: isClosed
                ? ImportRollbackState.completed
                : ImportRollbackState.exactMatch,
            dbId: match.read<String>('id'),
            expectedRevision: match.read<String>('updated_at'),
            reason: isClosed ? 'Task was $status' : null,
          ),
        );
      } else if (row.kind == ImportKind.event) {
        final title = row.title;
        final startsAt = row.instant('startsAt');
        final endsAt = row.instant('endsAt');
        final matches = (startsAt != null && endsAt != null)
            ? await db
                  .customSelect(
                    'SELECT id,title,updated_at FROM fixed_events '
                    'WHERE title=? AND starts_at=? AND ends_at=? AND deleted_at IS NULL',
                    variables: [
                      Variable.withString(title),
                      Variable.withString(startsAt.toUtc().toIso8601String()),
                      Variable.withString(endsAt.toUtc().toIso8601String()),
                    ],
                  )
                  .get()
            : <QueryRow>[];
        if (matches.isEmpty) {
          unmatched++;
          continue;
        }
        if (matches.length > 1) {
          items.add(
            ImportRollbackCandidate(
              localId: row.id,
              kind: row.kind,
              title: title,
              state: ImportRollbackState.ambiguous,
              candidateIds: [for (final m in matches) m.read<String>('id')],
              reason: 'Multiple matching events found (${matches.length})',
            ),
          );
          continue;
        }
        final match = matches.single;
        items.add(
          ImportRollbackCandidate(
            localId: row.id,
            kind: row.kind,
            title: title,
            state: ImportRollbackState.exactMatch,
            dbId: match.read<String>('id'),
            expectedRevision: match.read<String>('updated_at'),
          ),
        );
      }
    }
    return ImportRollbackPreview(
      sourceDigest: content.sourceDigest,
      title: document.title,
      fromReceipt: false,
      items: items,
      unmatchedCount: unmatched,
    );
  });

  Future<ImportRollbackResult> commitImportRollback(
    ImportRollbackPreview preview, {
    Set<String>? selectedLocalIds,
    Set<String>? confirmedProtectedLocalIds,
    void Function()? requireAccess,
  }) => db.transactionWithCommitGuard(() async {
    requireAccess?.call();
    final targets = preview.items.where((item) {
      if (selectedLocalIds != null &&
          !selectedLocalIds.contains(item.localId)) {
        return false;
      }
      return item.dbId != null &&
          item.state != ImportRollbackState.alreadyRemoved;
    }).toList();

    var removed = 0;
    var skipped = 0;
    var protectedSkipped = 0;
    final removedByKind = <ImportKind, int>{};

    // Delete in reverse dependency order so children/sessions clear cleanly.
    const order = [
      ImportKind.session,
      ImportKind.checklistItem,
      ImportKind.checklist,
      ImportKind.event,
      ImportKind.task,
      ImportKind.project,
      ImportKind.category,
    ];

    for (final kind in order) {
      for (final item in targets.where((t) => t.kind == kind)) {
        if (item.state == ImportRollbackState.conflict ||
            item.state == ImportRollbackState.ambiguous) {
          protectedSkipped++;
          continue;
        }
        if (item.protected &&
            !(confirmedProtectedLocalIds?.contains(item.localId) ?? false)) {
          protectedSkipped++;
          continue;
        }
        final dbId = item.dbId!;
        // Re-verify inside the transaction before mutating.
        if (item.expectedRevision != null &&
            !await _verifyRevisionMatches(kind, dbId, item.expectedRevision!)) {
          protectedSkipped++;
          continue;
        }
        switch (kind) {
          case ImportKind.session:
            await deleteSession(dbId);
          case ImportKind.checklistItem:
            await db.customUpdate(
              'DELETE FROM task_checklist WHERE id=?',
              variables: [Variable.withString(dbId)],
            );
          case ImportKind.checklist:
            await db.customUpdate(
              'DELETE FROM task_checklist_groups WHERE id=?',
              variables: [Variable.withString(dbId)],
            );
          case ImportKind.event:
            await deleteEvent(dbId);
          case ImportKind.task:
            final seriesRow = await db
                .customSelect(
                  'SELECT s.family_id FROM recurrence_occurrences o '
                  'JOIN recurrence_series s ON s.id=o.series_id WHERE o.task_id=?',
                  variables: [Variable.withString(dbId)],
                )
                .getSingleOrNull();
            if (seriesRow != null) {
              await moveToTrash(
                TrashKind.series,
                seriesRow.read<String>('family_id'),
              );
            } else {
              await deleteTask(dbId);
            }
          case ImportKind.project:
            final inUse = await db
                .customSelect(
                  'SELECT 1 FROM tasks WHERE project_id=? AND deleted_at IS NULL '
                  'UNION ALL SELECT 1 FROM fixed_events WHERE project_id=? AND deleted_at IS NULL LIMIT 1',
                  variables: [
                    Variable.withString(dbId),
                    Variable.withString(dbId),
                  ],
                )
                .getSingleOrNull();
            if (inUse != null) {
              skipped++;
              continue;
            }
            await moveToTrash(TrashKind.project, dbId);
          case ImportKind.category:
            final inUse = await db
                .customSelect(
                  'SELECT 1 FROM projects WHERE category_id=? AND deleted_at IS NULL '
                  'UNION ALL SELECT 1 FROM tasks WHERE category_id=? AND deleted_at IS NULL '
                  'UNION ALL SELECT 1 FROM fixed_events WHERE category_id=? AND deleted_at IS NULL LIMIT 1',
                  variables: [
                    Variable.withString(dbId),
                    Variable.withString(dbId),
                    Variable.withString(dbId),
                  ],
                )
                .getSingleOrNull();
            if (inUse != null) {
              skipped++;
              continue;
            }
            await moveToTrash(TrashKind.category, dbId);
        }
        removed++;
        removedByKind.update(kind, (c) => c + 1, ifAbsent: () => 1);
      }
    }

    if (preview.draftId != null && removed > 0) {
      final existing = await db
          .customSelect(
            'SELECT created_json FROM smart_import_receipts WHERE draft_id=?',
            variables: [Variable.withString(preview.draftId!)],
          )
          .getSingleOrNull();
      if (existing != null) {
        final decoded = jsonDecode(
          existing.read<String>('created_json'),
        ) as Map<String, dynamic>;
        final updatedJson = decoded.containsKey('_meta')
            ? {
                '_meta': {
                  ...(decoded['_meta'] as Map).cast<String, dynamic>(),
                  'rolledBackAt': DateTime.now().toUtc().toIso8601String(),
                },
                'items': decoded['items'],
              }
            : {
                '_meta': {
                  'title': preview.title,
                  'version': 1,
                  'rolledBackAt': DateTime.now().toUtc().toIso8601String(),
                },
                'items': decoded,
              };
        await db.customUpdate(
          'UPDATE smart_import_receipts SET created_json=? WHERE draft_id=?',
          variables: [
            Variable.withString(jsonEncode(updatedJson)),
            Variable.withString(preview.draftId!),
          ],
        );
      }
    }

    return ImportRollbackResult(
      removedCount: removed,
      skippedCount: skipped,
      protectedSkippedCount: protectedSkipped,
      removedByKind: Map.unmodifiable(removedByKind),
    );
  }, requireAccess);

  Future<bool> _verifyRevisionMatches(
    ImportKind kind,
    String id,
    String expectedRevision,
  ) async {
    final table = switch (kind) {
      ImportKind.category => 'categories',
      ImportKind.project => 'projects',
      ImportKind.task => 'tasks',
      ImportKind.event => 'fixed_events',
      ImportKind.session => 'work_sessions',
      ImportKind.checklist => 'task_checklist_groups',
      ImportKind.checklistItem => 'task_checklist',
    };
    final hasDeletedAt =
        kind != ImportKind.checklist && kind != ImportKind.checklistItem;
    final where = hasDeletedAt ? 'id=? AND deleted_at IS NULL' : 'id=?';
    final row = await db
        .customSelect(
          'SELECT updated_at FROM $table WHERE $where',
          variables: [Variable.withString(id)],
        )
        .getSingleOrNull();
    return row != null && row.read<String>('updated_at') == expectedRevision;
  }

  /// Resolves verified prior-import identities for subsequent/updated plans so
  /// existing categories/projects are safely reused and existing tasks/events
  /// are skipped (preserving user edits and completion) while new items apply.
  Future<({Map<String, String> destinations, Set<String> excluded})>
  resolvePriorImportMatches(ImportDocument document) async {
    final receipts = await db
        .customSelect(
          'SELECT draft_id,plan_digest,committed_at,created_json FROM smart_import_receipts ORDER BY committed_at DESC LIMIT 20',
        )
        .get();
    if (receipts.isEmpty) {
      return (
        destinations: const <String, String>{},
        excluded: const <String>{},
      );
    }

    final priorByLocalId =
        <String, ({ImportKind kind, String dbId, String? title})>{};
    for (final row in receipts) {
      final receipt = _decodeReceiptRow(row.read<String>('draft_id'), row);
      for (final entry in receipt.created.entries) {
        priorByLocalId.putIfAbsent(
          entry.key,
          () => (
            kind: entry.value.kind,
            dbId: entry.value.id,
            title: entry.value.title,
          ),
        );
      }
    }
    if (priorByLocalId.isEmpty) {
      return (
        destinations: const <String, String>{},
        excluded: const <String>{},
      );
    }

    Future<bool> liveExists(String table, String id) async {
      final hit = await db
          .customSelect(
            'SELECT 1 FROM $table WHERE id=? AND deleted_at IS NULL LIMIT 1',
            variables: [Variable.withString(id)],
          )
          .getSingleOrNull();
      return hit != null;
    }

    final destinations = <String, String>{};
    final excluded = <String>{};

    // 1. Reuse verified prior categories first so projects can check parent.
    for (final row in document.rows.where(
      (r) => r.kind == ImportKind.category,
    )) {
      final prior = priorByLocalId[row.id];
      if (prior == null || prior.kind != ImportKind.category) continue;
      final title = row.fields['title']?.toString().trim();
      if (prior.title != null &&
          title != null &&
          _sqliteNoCase(prior.title!) != _sqliteNoCase(title)) {
        continue;
      }
      if (await liveExists('categories', prior.dbId)) {
        destinations[row.id] = prior.dbId;
      }
    }

    // 2. Reuse verified prior projects whose parent category matches.
    for (final row in document.rows.where(
      (r) => r.kind == ImportKind.project,
    )) {
      final prior = priorByLocalId[row.id];
      if (prior == null || prior.kind != ImportKind.project) continue;
      final title = row.fields['title']?.toString().trim();
      if (prior.title != null &&
          title != null &&
          _sqliteNoCase(prior.title!) != _sqliteNoCase(title)) {
        continue;
      }
      final catLocalId = row.fields['categoryId']?.toString();
      final mappedCatId = catLocalId == null ? null : destinations[catLocalId];
      if (mappedCatId == null) continue;
      final hit = await db
          .customSelect(
            'SELECT category_id FROM projects WHERE id=? AND deleted_at IS NULL LIMIT 1',
            variables: [Variable.withString(prior.dbId)],
          )
          .getSingleOrNull();
      if (hit != null && hit.read<String>('category_id') == mappedCatId) {
        destinations[row.id] = prior.dbId;
      }
    }

    // 3. Skip verified prior tasks, events, and sessions to preserve live state.
    for (final row in document.rows) {
      if (row.kind != ImportKind.task &&
          row.kind != ImportKind.event &&
          row.kind != ImportKind.session) {
        continue;
      }
      final prior = priorByLocalId[row.id];
      if (prior == null || prior.kind != row.kind) continue;
      final table = switch (row.kind) {
        ImportKind.task => 'tasks',
        ImportKind.event => 'fixed_events',
        ImportKind.session => 'work_sessions',
        _ => '',
      };
      if (await liveExists(table, prior.dbId)) {
        excluded.add(row.id);
      }
    }

    // 4. Propagate exclusion to child rows of excluded tasks so no orphans remain.
    if (excluded.isNotEmpty) {
      var changed = true;
      while (changed) {
        changed = false;
        for (final row in document.rows) {
          if (excluded.contains(row.id)) continue;
          final parent =
              row.fields['parentId']?.toString() ??
              row.fields['taskId']?.toString();
          if (parent != null && excluded.contains(parent)) {
            excluded.add(row.id);
            changed = true;
          }
        }
      }
    }

    return (destinations: destinations, excluded: excluded);
  }
}
