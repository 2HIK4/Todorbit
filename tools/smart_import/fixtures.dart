import 'dart:convert';
import 'dart:typed_data';

const _header = {
  'format': 'todorbit-import',
  'version': 1,
  'title': 'Synthetic course',
};

typedef ImportFixture = ({
  Uint8List bytes,
  String outcome,
  String? diagnostic,
  Map<String, int> measures,
});

ImportFixture _fixture(
  Object document, {
  String outcome = 'ready',
  String? diagnostic,
  Map<String, int> measures = const {},
}) => (
  bytes: document is Uint8List
      ? document
      : Uint8List.fromList(utf8.encode(jsonEncode(document))),
  outcome: outcome,
  diagnostic: diagnostic,
  measures: measures,
);

Map<String, Object> _minimal([Map<String, Object?> fields = const {}]) => {
  ..._header,
  'tasks': [
    {'id': 'lesson', 'title': 'Read the example', ...fields},
  ],
};

/// A synthetic project with sections, lectures, checklists and scheduled work.
/// Start and end times are fixed fixtures. Only titles vary with the seed.
ImportFixture courseFixture({required int items, required int seed}) {
  if (items < 1 || items > 5000) {
    throw RangeError.range(items, 1, 5000, 'items');
  }
  if (items < 3) {
    return _fixture(
      {
        ..._header,
        'tasks': [
          for (var i = 0; i < items; i++)
            {'id': 'lesson_$i', 'title': 'Reading $i (seed $seed)'},
        ],
      },
      measures: {'items': items},
    );
  }
  final tasks = <Map<String, Object>>[];
  final groups = <Map<String, Object>>[];
  final checklistItems = <Map<String, Object>>[];
  final sessions = <Map<String, Object>>[];
  const topics = ['Structure', 'Examples', 'Practice', 'Assessment'];
  var remaining = items - 2;
  var references = 1; // Project → category.
  for (var section = 1; remaining > 0; section++) {
    final parent = 'section_$section';
    tasks.add({
      'id': parent,
      'title': '${topics[(seed + section) % topics.length]} $section',
      'projectId': 'course',
    });
    remaining--;
    references++;
    for (var lecture = 1; lecture <= 8 && remaining > 0; lecture++) {
      final id = '${parent}_lesson_$lecture';
      tasks.add({
        'id': id,
        'title': lecture == 2 || lecture == 3
            ? 'Guided exercise'
            : 'Lecture $section.$lecture · 日本語',
        'parentId': parent,
        'projectId': 'course',
        'status': lecture == 1 ? 'completed' : 'notStarted',
        'estimateMinutes': 25,
        if (lecture == 2) 'dependsOn': ['${parent}_lesson_1'],
        if (lecture == 3) 'deadline': '2099-03-17',
        if (lecture == 4) 'scheduledDay': '2099-03-18',
      });
      remaining--;
      references += lecture == 2 ? 3 : 2;
      if (lecture == 1 && remaining >= 2) {
        final group = '${parent}_review';
        groups.add({'id': group, 'title': 'Review', 'taskId': id});
        checklistItems.add({
          'id': '${group}_exercise',
          'title': 'Summarize the example',
          'taskId': id,
          'groupId': group,
          'done': true,
        });
        remaining -= 2;
        references += 3;
      }
      if (lecture == 2 && remaining > 0) {
        final day = (section % 28 + 1).toString().padLeft(2, '0');
        sessions.add({
          'id': '${parent}_session',
          'taskId': id,
          'startsAt': '2099-03-${day}T13:00:00+03:00',
          'endsAt': '2099-03-${day}T13:25:00+03:00',
        });
        remaining--;
        references++;
      }
    }
  }
  return _fixture(
    {
      ..._header,
      'title': 'Synthetic course $seed',
      'categories': [
        {'id': 'learning', 'title': 'Learning'},
      ],
      'projects': [
        {'id': 'course', 'title': 'Methods', 'categoryId': 'learning'},
      ],
      'tasks': tasks,
      'checklists': groups,
      'checklistItems': checklistItems,
      'sessions': sessions,
    },
    outcome: items > 250 ? 'rejected' : 'ready',
    diagnostic: items > 250 ? 'limit' : null,
    measures: {'items': items, 'references': references},
  );
}

Map<String, ImportFixture> importCorpus(int seed) {
  const cap = 1024 * 1024;
  final cases = <String, ImportFixture>{
    'minimal': _fixture(_minimal()),
    'long-text': _fixture(_minimal({'notes': 'é' * 16000})),
    'mixed': _fixture({
      ..._minimal({'deadline': '2099-03-17', 'notes': 'العربية · 日本語 · 📚'}),
      'events': [
        {
          'id': 'lecture',
          'title': 'Office hours',
          'startsAt': '2099-03-17T13:00:00+03:00',
          'endsAt': '2099-03-17T14:00:00+03:00',
        },
      ],
      'sessions': [
        {
          'id': 'study',
          'taskId': 'lesson',
          'startsAt': '2099-03-17T13:30:00+03:00',
          'endsAt': '2099-03-17T14:30:00+03:00',
        },
      ],
    }),
    for (final count in [25, 100, 249, 250, 251, 500, 1000, 5000])
      'course-$count': courseFixture(items: count, seed: seed),
  };
  void reject(String id, Object data, String code) {
    cases[id] = _fixture(data, outcome: 'rejected', diagnostic: code);
  }

  void repair(String id, Object data, String code) {
    cases[id] = _fixture(data, outcome: 'blocked-draft', diagnostic: code);
  }

  Uint8List raw(String text) => Uint8List.fromList(utf8.encode(text));

  reject('blank', raw(''), 'json');
  reject('truncated', raw('{"format":'), 'json');
  reject('executable-looking', raw('MZ synthetic non-JSON'), 'json');
  reject('invalid-utf8', Uint8List.fromList([0xc0, 0x80]), 'encoding');
  reject('duplicate-key', raw(r'{"id":1,"\u0069d":2}'), 'duplicateKey');
  reject('wrong-format', {..._minimal(), 'format': 'other'}, 'format');
  cases['version-2'] = _fixture({..._minimal(), 'version': 2});
  reject('version-3', {..._minimal(), 'version': 3}, 'version');
  reject('decimal-version', {..._minimal(), 'version': 1.0}, 'version');
  reject('missing-title', _minimal()..remove('title'), 'structure');
  reject('null-title', {..._minimal(), 'title': null}, 'structure');
  for (final field in ['tags', 'allDay', 'recurrence', 'unknown']) {
    reject('field-$field', _minimal({field: true}), 'unsupportedField');
  }
  reject('collection-type', {..._minimal(), 'tasks': {}}, 'structure');
  reject('empty-document', _header, 'empty');
  repair('bad-date', _minimal({'deadline': '2099-02-30'}), 'field.invalid');
  repair('null-status', _minimal({'status': null}), 'field.explicit_null');
  repair('wrong-priority', _minimal({'priority': 'high'}), 'field.invalid');
  repair(
    'missing-reference',
    _minimal({'parentId': 'missing'}),
    'reference.unavailable',
  );
  repair('missing-row-title', {
    ..._header,
    'tasks': [
      {'id': 'lesson'},
    ],
  }, 'field.required');
  for (final (id, starts, ends) in [
    ('no-offset', '2099-01-01T12:00:00', '2099-01-01T13:00:00Z'),
    ('backwards-interval', '2099-01-01T13:00:00Z', '2099-01-01T12:00:00Z'),
  ]) {
    repair(id, {
      ..._header,
      'events': [
        {'id': 'event', 'title': 'Event', 'startsAt': starts, 'endsAt': ends},
      ],
    }, id == 'no-offset' ? 'field.invalid' : 'interval.invalid');
  }
  repair('duplicate-id', {
    ..._header,
    'tasks': [
      {'id': 'same', 'title': 'One'},
      {'id': 'same', 'title': 'Two'},
    ],
  }, 'id.duplicate');
  repair('depth-of-hierarchy', {
    ..._header,
    'tasks': [
      {'id': 'a', 'title': 'A'},
      {'id': 'b', 'title': 'B', 'parentId': 'a'},
      {'id': 'c', 'title': 'C', 'parentId': 'b'},
    ],
  }, 'hierarchy.depth_or_cycle');
  repair('dependency-cycle', {
    ..._header,
    'tasks': [
      {
        'id': 'a',
        'title': 'A',
        'dependsOn': ['b'],
      },
      {
        'id': 'b',
        'title': 'B',
        'dependsOn': ['a'],
      },
    ],
  }, 'dependency.cycle');

  final base = jsonEncode(_minimal());
  for (final size in [cap - 1, cap, cap + 1]) {
    cases['bytes-$size'] = _fixture(
      raw(base.padRight(size)),
      outcome: size > cap ? 'rejected' : 'ready',
      diagnostic: size > cap ? 'limit' : null,
      measures: {'bytes': size},
    );
  }
  for (final count in [999, 1000, 1001]) {
    // A dense acyclic graph of 50 tasks. IDs and links are all valid.
    // One direct reference prevents the normalized list-only cap from
    // masking a missing aggregate check at the parser boundary.
    var remaining = count - 1;
    final tasks = List.generate(50, (i) {
      final length = remaining < i ? remaining : i;
      remaining -= length;
      return {
        'id': 't$i',
        'title': 'Task $i',
        if (i == 0) 'categoryId': 'learning',
        'dependsOn': [for (var j = 0; j < length; j++) 't$j'],
      };
    });
    cases['references-$count'] = _fixture(
      {
        ..._header,
        'categories': [
          {'id': 'learning', 'title': 'Learning'},
        ],
        'tasks': tasks,
      },
      outcome: count > 1000 ? 'rejected' : 'ready',
      diagnostic: count > 1000 ? 'limit' : null,
      measures: {'references': count},
    );
  }
  // These documents are structurally invalid even just inside the scanner
  // caps. Different rejection codes prove which layer rejected the payload.
  for (final depth in [9, 10, 11]) {
    cases['depth-$depth'] = _fixture(
      raw('${'[' * (depth - 1)}0${']' * (depth - 1)}'),
      outcome: 'rejected',
      diagnostic: depth > 10 ? 'limit' : 'structure',
      measures: {'depth': depth},
    );
  }
  for (final count in [299999, 300000, 300001]) {
    cases['values-$count'] = _fixture(
      raw('[${List.filled(count - 1, '0').join(',')}]'),
      outcome: 'rejected',
      diagnostic: count > 300000 ? 'limit' : 'structure',
      measures: {'values': count},
    );
  }
  return cases;
}

ImportFixture selectImportFixture(String name, int seed, int? items) {
  if (name == 'course') {
    return courseFixture(items: items ?? 25, seed: seed);
  }
  if (items != null) throw ArgumentError('Item count requires the course case');
  return importCorpus(seed)[name] ??
      (throw ArgumentError('Unknown fixture case: $name'));
}
