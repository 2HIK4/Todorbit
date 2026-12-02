import 'package:flutter/foundation.dart';

import '../../domain/models.dart';
import '../../domain/smart_import/import_document.dart';

const smartImportFixtureEnabled =
    kDebugMode && bool.fromEnvironment('TODORBIT_SMART_IMPORT_PREVIEW');

/// An opt-in synthetic source for the actual preview route.
ImportDocument smartImportFixture({DateTime? now}) {
  final clock = now ?? DateTime.now();
  final day = DateTime(clock.year, clock.month, clock.day + 1);
  final scheduled = DateTime(day.year, day.month, day.day, 10);
  String instant(int minutes) =>
      scheduled.add(Duration(minutes: minutes)).toUtc().toIso8601String();
  return ImportDocument(
    title: 'Astronomy course',
    sourceName: 'Preview fixture',
    rows: [
      ImportRow(ImportKind.category, 'study', {'title': 'Study sample'}),
      ImportRow(ImportKind.project, 'astronomy', {
        'title': 'Astronomy',
        'categoryId': 'study',
      }),
      ImportRow(ImportKind.task, 'orbits', {
        'title': 'Section 1 · Orbits',
        'projectId': 'astronomy',
      }),
      ImportRow(ImportKind.task, 'gravity', {
        'title': 'Gravity and circular motion',
        'parentId': 'orbits',
        'projectId': 'astronomy',
        'estimateMinutes': 45,
        'scheduledDay': localDate(day),
      }),
      ImportRow(ImportKind.task, 'practice', {
        'title': 'Practice orbital calculations',
        'parentId': 'orbits',
        'projectId': 'astronomy',
        'estimateMinutes': 30,
        'dependsOn': ['gravity'],
        'deadline': localDate(DateTime(day.year, day.month, day.day + 3)),
      }),
      ImportRow(ImportKind.checklist, 'review', {
        'title': 'Lesson review',
        'taskId': 'gravity',
      }),
      ImportRow(ImportKind.checklistItem, 'notes', {
        'title': 'Review the notes',
        'taskId': 'gravity',
        'groupId': 'review',
        'done': true,
      }),
      ImportRow(ImportKind.checklistItem, 'questions', {
        'title': 'Write two questions',
        'taskId': 'gravity',
        'groupId': 'review',
      }),
      ImportRow(ImportKind.event, 'seminar', {
        'title': 'Course seminar',
        'projectId': 'astronomy',
        'startsAt': instant(30),
        'endsAt': instant(95),
      }),
      ImportRow(ImportKind.session, 'gravity_work', {
        'taskId': 'gravity',
        'startsAt': instant(0),
        'endsAt': instant(45),
      }),
      ImportRow(ImportKind.task, 'telescope', {
        'title': 'Choose a telescope project',
        'projectId': 'astronomy',
        'estimateMinutes': 25,
        'repeat': 'weekly',
      }),
      ImportRow(ImportKind.task, 'reading', {
        'title': 'Read the course introduction',
      }),
    ],
  );
}
