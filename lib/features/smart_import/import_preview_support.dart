import 'package:flutter/material.dart';

import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_plan.dart';

String importKindLabel(ImportKind kind) => switch (kind) {
  ImportKind.category => 'Category',
  ImportKind.project => 'Project',
  ImportKind.task => 'Task',
  ImportKind.checklist => 'Checklist',
  ImportKind.checklistItem => 'Checklist item',
  ImportKind.event => 'Event',
  ImportKind.session => 'Work session',
};

IconData importKindIcon(ImportKind kind) => switch (kind) {
  ImportKind.category => Icons.folder_outlined,
  ImportKind.project => Icons.folder_copy_outlined,
  ImportKind.task => Icons.task_alt_outlined,
  ImportKind.checklist => Icons.checklist,
  ImportKind.checklistItem => Icons.check_box_outlined,
  ImportKind.event => Icons.event_outlined,
  ImportKind.session => Icons.schedule,
};

String importRowLabel(ImportReviewRow row, ImportPlan plan) {
  final original = row.original.fields['title'];
  if (original is String && original.trim().isNotEmpty) return original.trim();
  if (row.kind == ImportKind.session) {
    final taskId = row.text('taskId');
    final task = plan.rows.where((item) => item.id == taskId).firstOrNull;
    if (task != null && task.title.isNotEmpty) return task.title;
  }
  return 'Untitled ${importKindLabel(row.kind).toLowerCase()}';
}

String importIssueText(ImportDiagnostic issue) => switch (issue.code) {
  'field.required' => 'Provide ${issue.field ?? 'the required value'}.',
  'field.invalid' ||
  'field.explicit_null' => 'Correct ${issue.field ?? 'the value'}.',
  'field.unsupported' =>
    '${issue.field ?? 'This field'} is unsupported. Remove it or exclude the item.',
  'id.invalid' => 'Enter a valid local identifier.',
  'id.duplicate' => 'Choose a distinct local identifier and review its links.',
  'reference.unavailable' =>
    'Choose an included item for ${issue.field ?? 'this link'}.',
  'reference.category_mismatch' => 'The project and category must match.',
  'reference.checklist_mismatch' =>
    'Choose a checklist belonging to this task.',
  'dependency.cycle' => 'Remove a prerequisite link to break the cycle.',
  'hierarchy.depth_or_cycle' =>
    'Choose a top-level parent or make this a top-level task.',
  'session.closed_task' => 'Choose an open task for this session.',
  'interval.invalid' =>
    'Choose a supported range with the end after the start.',
  'selection.empty' => 'Include at least one task or event.',
  'document.title_required' => 'Enter an import title.',
  'document.unsafe_source_url' =>
    'The source link is invalid. Correct or remove it.',
  'destination.name_taken' =>
    'Choose an existing destination or change the proposed name.',
  'destination.changed' ||
  'destination.invalid' => 'Choose an available destination again.',
  'destination.duplicate_name' => 'Use a distinct name for this destination.',
  'duplicate.exact_document' => 'This source matches an earlier import. Review before creating another copy.',
  'duplicate.existing_title' => 'An existing task has the same title.',
  'duplicate.existing_interval' =>
    'An existing item has the same name and time.',
  'duplicate.proposed' => 'Another proposed item looks similar.',
  'duplicate.source_id' =>
    'Another proposed item has the same source identifier.',
  'calendar.overlap_existing' => 'Overlaps an existing commitment.',
  'calendar.overlap_all_day' => 'Overlaps an existing all-day commitment.',
  'calendar.overlap_proposed' => 'Overlaps another proposed item.',
  'calendar.context_limit' || 'duplicate.context_too_dense' =>
    'The comparison is too large. Review a smaller selection.',
  'session.elapsed' => 'This planned session ends in the past.',
  'confirm.sync_reconciliation' =>
    'Finish Sync recovery before applying this draft.',
  _ => 'Review this value before applying.',
};

String importIssueDetail(ImportDiagnostic issue) => switch (issue.code) {
  'destination.name_taken' => 'A category or project with this name already exists. Reuse the existing destination or rename this one to avoid a collision.',
  'destination.changed' || 'destination.invalid' => 'The previously selected destination is no longer available. Pick a valid existing destination or create a new one.',
  'destination.duplicate_name' => 'Two proposed projects in the same category share this name. Rename one of them.',
  'duplicate.existing_title' => 'An existing live task has the same title. Skip it to keep your existing task untouched, or include it to create another copy.',
  'duplicate.existing_interval' => 'An existing calendar item has the same name and time. Skip it to avoid a duplicate.',
  'duplicate.exact_document' => 'This file matches an earlier import. Review before creating duplicate items.',
  'session.elapsed' => 'This planned session is in the past. Adjust its time or exclude it if no longer needed.',
  'calendar.overlap_existing' || 'calendar.overlap_all_day' =>
    'This proposed time overlaps an existing live commitment on your calendar.',
  'calendar.overlap_proposed' =>
    'This proposed time overlaps another proposed item in this draft.',
  'reference.unavailable' => 'It links to an item that is missing or excluded. Restore the linked item or update this link.',
  'dependency.cycle' => 'Prerequisites form a cycle. Remove one dependency link so tasks can be ordered.',
  _ => 'Inspect this item and edit or exclude it before applying.',
};

Iterable<String> importRowLinks(ImportRow row) sync* {
  for (final key in [
    'parentId',
    'categoryId',
    'projectId',
    'taskId',
    'groupId',
  ]) {
    if (row.fields[key] case final String value) yield value;
  }
  if (row.fields['dependsOn'] case final List items) {
    yield* items.whereType<String>();
  }
}

/// A closure for explicit include/exclude/remove operations. The editor can
/// instead repair individual links before changing inclusion.
Set<String> importRelatedIds(
  ImportPlan plan,
  Set<String> ids, {
  required bool include,
}) {
  final edges = <String, Set<String>>{};
  for (final row in plan.rows) {
    for (final target in importRowLinks(row.original)) {
      final from = include ? row.id : target;
      final to = include ? target : row.id;
      edges.putIfAbsent(from, () => {}).add(to);
    }
  }
  final known = plan.rows.map((row) => row.id).toSet();
  final seen = {...ids};
  final queue = ids.toList();
  for (var cursor = 0; cursor < queue.length; cursor++) {
    for (final id in edges[queue[cursor]] ?? const <String>{}) {
      if (known.contains(id) && seen.add(id)) queue.add(id);
    }
  }
  return seen;
}
