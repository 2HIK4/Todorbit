import 'import_document.dart';
import 'import_plan.dart';

class ImportDraft {
  ImportDraft({
    required this.id,
    required this.generation,
    required this.content,
    this.revision = 0,
    this.attemptDigest,
    Iterable<ImportContent> undo = const [],
    Iterable<ImportContent> redo = const [],
  }) : undo = List.unmodifiable(undo.take(ImportLimits.undoEntries + 1)),
       redo = List.unmodifiable(redo.take(ImportLimits.undoEntries + 1)) {
    if (!ImportValidator.idPattern.hasMatch(id) ||
        generation.length > 256 ||
        revision < 0 ||
        this.undo.length + this.redo.length > ImportLimits.undoEntries ||
        (attemptDigest != null &&
            !RegExp(r'^[0-9a-f]{64}$').hasMatch(attemptDigest!))) {
      throw const FormatException('Invalid draft checkpoint');
    }
  }

  final String id;
  final String generation;
  final ImportContent content;
  final int revision;
  final String? attemptDigest;
  final List<ImportContent> undo;
  final List<ImportContent> redo;

  ImportDraft edit(void Function(ImportDraftEdits edits) change) {
    _requireEditable();
    final edits = ImportDraftEdits(content);
    change(edits);
    final history = [...undo, content];
    if (history.length > ImportLimits.undoEntries) history.removeAt(0);
    return _replace(edits.finish(), history, const []);
  }

  ImportDraft undoEdit() {
    _requireEditable();
    return undo.isEmpty
        ? this
        : _replace(undo.last, undo.take(undo.length - 1), [...redo, content]);
  }

  ImportDraft redoEdit() {
    _requireEditable();
    return redo.isEmpty
        ? this
        : _replace(redo.last, [...undo, content], redo.take(redo.length - 1));
  }

  ImportDraft markAttempt(String digest) {
    _requireEditable();
    return ImportDraft(
      id: id,
      generation: generation,
      content: content,
      revision: revision,
      attemptDigest: digest,
      undo: undo,
      redo: redo,
    );
  }

  ImportDraft reviewAgain(String currentGeneration, {required String newId}) =>
      ImportDraft(
        id: currentGeneration == generation ? id : newId,
        generation: currentGeneration,
        content: content,
        revision: revision + 1,
        undo: undo,
        redo: redo,
      );

  void _requireEditable() {
    if (attemptDigest != null) {
      throw StateError('Import confirmation must be reconciled before editing');
    }
  }

  ImportDraft _replace(
    ImportContent updated,
    Iterable<ImportContent> undo,
    Iterable<ImportContent> redo,
  ) => ImportDraft(
    id: id,
    generation: generation,
    content: updated,
    revision: revision + 1,
    undo: undo,
    redo: redo,
  );

  Map<String, Object?> toRecord() => {
    'id': id,
    'generation': generation,
    'revision': revision,
    'attemptDigest': attemptDigest,
    'content': content.toRecord(),
    'undo': undo.map((item) => item.toRecord()).toList(),
    'redo': redo.map((item) => item.toRecord()).toList(),
  };

  factory ImportDraft.fromRecord(Map<String, Object?> value) {
    ImportContent decode(Object? item) =>
        ImportContent.fromRecord((item as Map).cast<String, Object?>());
    return ImportDraft(
      id: value['id'] as String,
      generation: value['generation'] as String,
      revision: value['revision'] as int,
      attemptDigest: value['attemptDigest'] as String?,
      content: decode(value['content']),
      undo: (value['undo'] as List).map(decode),
      redo: (value['redo'] as List).map(decode),
    );
  }
}

class ImportDraftEdits {
  ImportDraftEdits(ImportContent original)
    : _original = original,
      _document = original.document,
      _rows = original.document.rows.toList(),
      _excluded = original.excluded.toSet(),
      _destinations = Map.of(original.destinations);

  final ImportContent _original;
  ImportDocument _document;
  final List<ImportRow> _rows;
  final Set<String> _excluded;
  final Map<String, String> _destinations;

  void add(ImportRow item) {
    if (_rows.length >= ImportLimits.rows) {
      throw const FormatException('Draft item limit reached');
    }
    _rows.add(item);
  }

  /// Indexed edits let the preview repair duplicate IDs without losing a row.
  void replace(int index, ImportRow item) {
    final old = _rows[index];
    _rows[index] = item;
    if (old.id != item.id && !_rows.any((row) => row.id == old.id)) {
      if (_excluded.remove(old.id)) _excluded.add(item.id);
      final destination = _destinations.remove(old.id);
      if (destination != null) _destinations[item.id] = destination;
    }
  }

  void remove(int index) {
    final id = _rows.removeAt(index).id;
    if (!_rows.any((row) => row.id == id)) {
      _excluded.remove(id);
      _destinations.remove(id);
    }
  }

  void include(Iterable<String> ids, {required bool included}) {
    final known = _rows.map((row) => row.id).toSet();
    for (final id in ids) {
      if (!known.contains(id)) throw ArgumentError('Unknown draft item');
      if (included) {
        _excluded.remove(id);
      } else {
        _excluded.add(id);
      }
    }
  }

  /// [index] is the final index after removal.
  void move(int from, int index) {
    RangeError.checkValidIndex(index, _rows);
    _rows.insert(index, _rows.removeAt(from));
  }

  void updateFields(
    int index,
    Map<String, Object?> values, {
    Iterable<String> clear = const [],
  }) {
    final row = _rows[index];
    final fields = {...row.fields, ...values};
    clear.forEach(fields.remove);
    replace(index, ImportRow(row.kind, row.id, fields));
  }

  void changeParent(int index, String? parentId) {
    if (_rows[index].kind != ImportKind.task) {
      throw ArgumentError('Only task rows have a parent');
    }
    updateFields(
      index,
      parentId == null ? {} : {'parentId': parentId},
      clear: parentId == null ? const ['parentId'] : const [],
    );
  }

  void schedule(String id, String taskId, DateTime startsAt, DateTime endsAt) {
    add(
      ImportRow(ImportKind.session, id, {
        'taskId': taskId,
        'startsAt': startsAt.toUtc().toIso8601String(),
        'endsAt': endsAt.toUtc().toIso8601String(),
      }),
    );
  }

  void reschedule(int index, DateTime startsAt, DateTime endsAt) {
    if (_rows[index].kind != ImportKind.session &&
        _rows[index].kind != ImportKind.event) {
      throw ArgumentError('Only events and sessions have timed intervals');
    }
    updateFields(index, {
      'startsAt': startsAt.toUtc().toIso8601String(),
      'endsAt': endsAt.toUtc().toIso8601String(),
    });
  }

  void mapDestination(String localId, String? existingId) {
    if (!_rows.any(
      (row) =>
          row.id == localId &&
          (row.kind == ImportKind.category || row.kind == ImportKind.project),
    )) {
      throw ArgumentError(
        'Only category and project rows can map to live data',
      );
    }
    if (existingId == null) {
      _destinations.remove(localId);
    } else {
      _destinations[localId] = existingId;
    }
  }

  void updateMetadata({required String title, required String? sourceUrl}) {
    _document = ImportDocument(
      title: title,
      rows: _rows,
      description: _document.description,
      sourceName: _document.sourceName,
      sourceId: _document.sourceId,
      sourceUrl: sourceUrl,
      sourceTimeZone: _document.sourceTimeZone,
    );
  }

  ImportContent finish() => ImportContent(
    _document.withRows(_rows),
    excluded: _excluded,
    destinations: _destinations,
    sourceDigest: _original.sourceDigest,
  );
}
