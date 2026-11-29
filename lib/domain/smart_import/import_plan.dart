import '../models.dart';
import 'import_document.dart';

class ImportReviewRow {
  ImportReviewRow(
    this.index,
    this.original,
    this.included,
    Map<String, Object?> normalized,
  ) : fields = Map.unmodifiable(normalized);

  final int index;
  final ImportRow original;
  final bool included;
  final Map<String, Object?> fields;

  ImportKind get kind => original.kind;
  String get id => original.id;
  String? text(String field) => fields[field] as String?;
  String get title => text('title') ?? '';
  DateTime? instant(String field) {
    final value = text(field);
    return value == null ? null : parseImportInstant(value);
  }

  List<String> get dependencies =>
      (fields['dependsOn'] as List?)?.cast<String>() ?? const [];

  ImportFieldPresence presence(String field) {
    if (!ImportValidator.supportedFields[kind]!.contains(field)) {
      return ImportFieldPresence.unsupported;
    }
    if (!original.fields.containsKey(field)) {
      return fields.containsKey(field)
          ? ImportFieldPresence.defaultValue
          : ImportFieldPresence.missing;
    }
    return original.fields[field] == null
        ? ImportFieldPresence.explicitNull
        : ImportFieldPresence.explicitValue;
  }
}

class ImportPlan {
  ImportPlan(
    this.content,
    Iterable<ImportReviewRow> rows,
    Iterable<ImportDiagnostic> diagnostics, {
    this.contextDigest = '',
    this.capturesSync = false,
  }) : rows = List.unmodifiable(rows),
       diagnostics = List.unmodifiable(diagnostics);

  final ImportContent content;
  final List<ImportReviewRow> rows;
  final List<ImportDiagnostic> diagnostics;
  final String contextDigest;
  final bool capturesSync;

  bool get canApply =>
      !diagnostics.any((d) => d.severity == ImportSeverity.error);
  late final String digest = importDigest([content.toRecord(), contextDigest]);
  Iterable<ImportReviewRow> get included => rows.where((row) => row.included);

  int get skipped => rows.length - included.length;
  int get mappedDestinations =>
      included.where((row) => content.destinations.containsKey(row.id)).length;

  Iterable<ImportReviewRow> childrenOf(String parentId) => rows.where(
    (row) => row.kind == ImportKind.task && row.text('parentId') == parentId,
  );

  Map<ImportKind, int> get creates {
    final counts = <ImportKind, int>{};
    for (final row in included) {
      if (!content.destinations.containsKey(row.id)) {
        counts.update(row.kind, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    return Map.unmodifiable(counts);
  }

  Iterable<ImportReviewRow> get unscheduledTasks {
    final scheduled = {
      for (final row in included)
        if (row.kind == ImportKind.session) row.text('taskId'),
    };
    return included.where(
      (row) => row.kind == ImportKind.task && !scheduled.contains(row.id),
    );
  }

  Iterable<ImportReviewRow> commitments(ImportDayRange range) {
    final start = DateTime.parse(range.first);
    final through = DateTime.parse(range.last);
    final end = DateTime(through.year, through.month, through.day + 1);
    return included.where((row) {
      if (row.kind == ImportKind.task) {
        return ['scheduledDay', 'deadline'].any((field) {
          final day = row.text(field);
          return day != null &&
              day.compareTo(range.first) >= 0 &&
              day.compareTo(range.last) <= 0;
        });
      }
      final begins = row.instant('startsAt');
      final finishes = row.instant('endsAt');
      return begins != null &&
          finishes != null &&
          importIntervalsOverlap(begins, finishes, start, end);
    });
  }

  ImportPlan withContext(
    List<ImportDiagnostic> extra,
    String fingerprint, {
    required bool capturesSync,
  }) => ImportPlan(
    content,
    rows,
    [...diagnostics, ...extra],
    contextDigest: fingerprint,
    capturesSync: capturesSync,
  );
}

abstract final class ImportValidator {
  static final idPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$');
  static const _taskFields = {
    'title',
    'notes',
    'status',
    'priority',
    'scheduledDay',
    'deadline',
    'estimateMinutes',
    'remainingMinutes',
    'schedulingLocked',
    'parentId',
    'categoryId',
    'projectId',
    'dependsOn',
    'sourceId',
  };
  static const supportedFields = {
    ImportKind.category: {'title'},
    ImportKind.project: {'title', 'categoryId'},
    ImportKind.task: _taskFields,
    ImportKind.checklist: {'title', 'taskId'},
    ImportKind.checklistItem: {'title', 'taskId', 'groupId', 'done'},
    ImportKind.event: {
      'title',
      'notes',
      'location',
      'startsAt',
      'endsAt',
      'categoryId',
      'projectId',
      'sourceId',
    },
    ImportKind.session: {'taskId', 'startsAt', 'endsAt', 'sourceId'},
  };

  static const _references = {
    'categoryId': ImportKind.category,
    'projectId': ImportKind.project,
    'parentId': ImportKind.task,
    'taskId': ImportKind.task,
    'groupId': ImportKind.checklist,
  };

  /// Structural validation checks field shape before semantic checks follow links.
  /// Excluded rows remain inspectable and cannot introduce unchecked links.
  static ImportPlan plan(ImportContent content) {
    final document = content.document;
    final diagnostics = <ImportDiagnostic>[];
    final rows = <ImportReviewRow>[];
    final byId = <String, ImportReviewRow>{};
    final categoryNames = <String>{};
    final projectNames = <(String?, String)>{};
    final sourceIds = <(ImportKind, String)>{};
    final signatures = <(ImportKind, String, String?, String?, String?)>{};

    void add(
      String code,
      ImportSeverity severity, {
      ImportReviewRow? row,
      String? field,
      String? relatedId,
    }) => diagnostics.add(
      ImportDiagnostic(
        code,
        row?.included == false ? ImportSeverity.info : severity,
        row: row?.index,
        field: field,
        relatedId: relatedId,
      ),
    );

    if (document.title.trim().isEmpty) {
      add('document.title_required', ImportSeverity.error, field: 'title');
    }
    if (document.sourceUrl case final String url) {
      final uri = Uri.tryParse(url);
      if (uri == null ||
          uri.scheme != 'https' ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty ||
          RegExp(r'[\x00-\x20\x7f]').hasMatch(url)) {
        add(
          'document.unsafe_source_url',
          ImportSeverity.error,
          field: 'sourceUrl',
        );
      }
    }

    for (final (index, source) in document.rows.indexed) {
      final included = !content.excluded.contains(source.id);
      final normalized = <String, Object?>{};
      final issues = <(String, String)>[];
      for (final entry in source.fields.entries) {
        final field = entry.key;
        final value = entry.value;
        if (!supportedFields[source.kind]!.contains(field)) {
          issues.add(('field.unsupported', field));
          continue;
        }
        if (value == null) {
          issues.add(('field.explicit_null', field));
          continue;
        }
        final normalizedValue = _normalizeField(field, value);
        if (normalizedValue == null) {
          issues.add(('field.invalid', field));
          continue;
        }
        normalized[field] = normalizedValue;
      }

      final requiredFields = switch (source.kind) {
        ImportKind.session => const ['taskId', 'startsAt', 'endsAt'],
        ImportKind.event => const ['title', 'startsAt', 'endsAt'],
        ImportKind.project => const ['title', 'categoryId'],
        ImportKind.checklistItem => const ['title', 'taskId'],
        ImportKind.checklist => const ['title', 'taskId'],
        _ => const ['title'],
      };
      for (final field in requiredFields) {
        if (!source.fields.containsKey(field)) {
          issues.add(('field.required', field));
        }
      }
      if (source.kind == ImportKind.task) {
        normalized.putIfAbsent('status', () => TaskStatus.notStarted.name);
        normalized.putIfAbsent('priority', () => 0);
        normalized.putIfAbsent('schedulingLocked', () => false);
      }
      if (source.kind == ImportKind.task || source.kind == ImportKind.event) {
        normalized.putIfAbsent('notes', () => '');
      }
      if (source.kind == ImportKind.event) {
        normalized.putIfAbsent('location', () => '');
      }
      if (source.kind == ImportKind.checklistItem) {
        normalized.putIfAbsent('done', () => false);
      }
      final row = ImportReviewRow(index, source, included, normalized);
      rows.add(row);
      if (!idPattern.hasMatch(source.id)) {
        add('id.invalid', ImportSeverity.error, row: row, field: 'id');
      }
      if (byId.containsKey(source.id)) {
        add('id.duplicate', ImportSeverity.error, row: row, field: 'id');
      } else {
        byId[source.id] = row;
      }
      for (final (code, field) in issues) {
        add(code, ImportSeverity.error, row: row, field: field);
      }
    }

    final active = rows.where((row) => row.included);
    if (!active.any(
      (row) => row.kind == ImportKind.task || row.kind == ImportKind.event,
    )) {
      add('selection.empty', ImportSeverity.error);
    }
    for (final entry in content.destinations.entries) {
      final row = byId[entry.key];
      if (row == null ||
          row.kind != ImportKind.category && row.kind != ImportKind.project ||
          !idPattern.hasMatch(entry.value)) {
        add(
          'destination.invalid',
          ImportSeverity.error,
          row: row,
          field: 'destination',
        );
      }
    }
    for (final row in active) {
      if (row.text('sourceId') case final String sourceId
          when sourceId.isNotEmpty && !sourceIds.add((row.kind, sourceId))) {
        add(
          'duplicate.source_id',
          ImportSeverity.warning,
          row: row,
          field: 'sourceId',
        );
      }
      ImportReviewRow? reference(String field) {
        final id = row.text(field);
        if (id == null) return null;
        final target = byId[id];
        if (target == null ||
            !target.included ||
            target.kind != _references[field]) {
          add(
            'reference.unavailable',
            ImportSeverity.error,
            row: row,
            field: field,
            relatedId: id,
          );
          return null;
        }
        return target;
      }

      final category = reference('categoryId');
      final project = reference('projectId');
      final parent = reference('parentId');
      final task = reference('taskId');
      final checklist = reference('groupId');
      if (category != null &&
          project != null &&
          project.text('categoryId') != category.id) {
        add(
          'reference.category_mismatch',
          ImportSeverity.error,
          row: row,
          field: 'categoryId',
        );
      }
      if (checklist != null && checklist.text('taskId') != task?.id) {
        add(
          'reference.checklist_mismatch',
          ImportSeverity.error,
          row: row,
          field: 'groupId',
        );
      }
      if (parent != null &&
          (parent.id == row.id || parent.text('parentId') != null)) {
        add(
          'hierarchy.depth_or_cycle',
          ImportSeverity.error,
          row: row,
          field: 'parentId',
        );
      }
      for (final id in row.dependencies) {
        final target = byId[id];
        if (target == null ||
            !target.included ||
            target.kind != ImportKind.task) {
          add(
            'reference.unavailable',
            ImportSeverity.error,
            row: row,
            field: 'dependsOn',
            relatedId: id,
          );
        }
      }
      if (row.kind == ImportKind.session &&
          [
            TaskStatus.completed.name,
            TaskStatus.cancelled.name,
          ].contains(task?.text('status'))) {
        add(
          'session.closed_task',
          ImportSeverity.error,
          row: row,
          field: 'taskId',
        );
      }
      final start = row.instant('startsAt');
      final end = row.instant('endsAt');
      if (start != null &&
          end != null &&
          (!start.isBefore(end) ||
              end.difference(start).inDays >= ImportLimits.calendarDays - 1)) {
        add(
          'interval.invalid',
          ImportSeverity.error,
          row: row,
          field: 'endsAt',
        );
      }
      if (!content.destinations.containsKey(row.id)) {
        if (row.kind == ImportKind.category &&
                !categoryNames.add(row.title.toLowerCase()) ||
            row.kind == ImportKind.project &&
                !projectNames.add((category?.id, row.title))) {
          add(
            'destination.duplicate_name',
            ImportSeverity.error,
            row: row,
            field: 'title',
          );
        }
      }
      final signatureTitle = row.kind == ImportKind.session
          ? row.text('taskId') ?? ''
          : row.title;
      if ([
            ImportKind.task,
            ImportKind.event,
            ImportKind.session,
          ].contains(row.kind) &&
          !signatures.add((
            row.kind,
            signatureTitle.toLowerCase(),
            row.text('projectId') ?? row.text('categoryId'),
            row.text('startsAt') ?? row.text('scheduledDay'),
            row.text('endsAt') ?? row.text('deadline'),
          ))) {
        add('duplicate.proposed', ImportSeverity.warning, row: row);
      }
    }

    final tasks = {
      for (final entry in byId.entries)
        if (entry.value.kind == ImportKind.task && entry.value.included)
          entry.key: entry.value,
    };
    final visited = <String>{};
    final visiting = <String>{};
    void visit(ImportReviewRow row) {
      if (visited.contains(row.id)) return;
      if (!visiting.add(row.id)) {
        add(
          'dependency.cycle',
          ImportSeverity.error,
          row: row,
          field: 'dependsOn',
        );
        return;
      }
      for (final id in row.dependencies) {
        final target = tasks[id];
        if (target != null) visit(target);
      }
      visiting.remove(row.id);
      visited.add(row.id);
    }

    // The document cap bounds recursion and validation work.
    for (final row in tasks.values) {
      visit(row);
    }
    return ImportPlan(content, rows, diagnostics);
  }

  static Object? _normalizeField(String field, Object value) {
    switch (field) {
      case 'title':
        return value is String && value.trim().isNotEmpty ? value.trim() : null;
      case 'notes':
      case 'location':
      case 'sourceId':
        return value is String ? value : null;
      case 'status':
        return value is String &&
                TaskStatus.values.any((status) => status.name == value)
            ? value
            : null;
      case 'priority':
        return value is int && value >= 0 && value <= 3 ? value : null;
      case 'remainingMinutes':
      case 'estimateMinutes':
        return value is int &&
                value >= (field == 'remainingMinutes' ? 0 : 1) &&
                value <= 2147483647
            ? value
            : null;
      case 'schedulingLocked':
      case 'done':
        return value is bool ? value : null;
      case 'deadline':
      case 'scheduledDay':
        return value is String && parseImportDay(value) != null ? value : null;
      case 'startsAt':
      case 'endsAt':
        return value is String
            ? parseImportInstant(value)?.toIso8601String()
            : null;
      case 'dependsOn':
        return value is List &&
                value.every((id) => id is String && idPattern.hasMatch(id)) &&
                value.toSet().length == value.length
            ? List<String>.unmodifiable(value.cast<String>())
            : null;
      default:
        return value is String && idPattern.hasMatch(value) ? value : null;
    }
  }
}
