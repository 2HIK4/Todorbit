part of 'life_repository.dart';

extension TaskCompositionRepository on LifeRepository {
  Future<List<TaskChecklistGroup>> checklistGroups() async =>
      (await db
              .customSelect(
                'SELECT * FROM task_checklist_groups ORDER BY position,created_at,id',
              )
              .get())
          .map(
            (row) => TaskChecklistGroup(
              id: row.read<String>('id'),
              taskId: row.read<String>('task_id'),
              title: row.read<String>('title'),
              position: row.read<int>('position'),
              updatedAt: DateTime.parse(row.read<String>('updated_at')),
            ),
          )
          .toList();

  Future<TaskChecklistGroup> addChecklistGroup(
    String taskId,
    String title,
  ) async {
    if (title.trim().isEmpty) throw ArgumentError('Enter a checklist name');
    final id = _uuid.v4();
    return db.transaction(() async {
      await _requireActiveTask(taskId);
      final position =
          (await db
                  .customSelect(
                    'SELECT coalesce(max(position),-1)+1 AS n FROM task_checklist_groups WHERE task_id=?',
                    variables: [Variable.withString(taskId)],
                  )
                  .getSingle())
              .read<int>('n');
      final now = DateTime.now().toUtc();
      await db.customStatement(
        'INSERT INTO task_checklist_groups(id,task_id,title,position,created_at,updated_at) VALUES(?,?,?,?,?,?)',
        [
          id,
          taskId,
          title.trim(),
          position,
          now.toIso8601String(),
          now.toIso8601String(),
        ],
      );
      return TaskChecklistGroup(
        id: id,
        taskId: taskId,
        title: title.trim(),
        position: position,
        updatedAt: now,
      );
    });
  }

  Future<void> renameChecklistGroup(
    TaskChecklistGroup group,
    String title,
  ) async {
    if (title.trim().isEmpty) throw ArgumentError('Enter a checklist name');
    final changed = await db.customUpdate(
      'UPDATE task_checklist_groups SET title=?,updated_at=? WHERE id=? AND updated_at=?',
      variables: [
        Variable.withString(title.trim()),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
        Variable.withString(group.id),
        Variable.withString(group.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (changed != 1) throw StateError('Checklist changed; reopen it');
  }

  Future<void> removeChecklistGroup(
    TaskChecklistGroup group,
    List<TaskChecklistItem> reviewedItems,
  ) => db.transaction(() async {
    final current = (await checklistItems())
        .where((item) => item.groupId == group.id)
        .toList();
    if (current.length != reviewedItems.length ||
        current.any(
          (item) => !reviewedItems.any(
            (old) => old.id == item.id && old.updatedAt == item.updatedAt,
          ),
        )) {
      throw StateError('Checklist items changed; review removal again');
    }
    for (final item in current) {
      await removeChecklistItem(item);
    }
    final changed = await db.customUpdate(
      'DELETE FROM task_checklist_groups WHERE id=? AND updated_at=?',
      variables: [
        Variable.withString(group.id),
        Variable.withString(group.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (changed != 1) {
      throw StateError('Checklist changed; review removal again');
    }
  });

  Future<void> moveChecklistGroup(
    TaskChecklistGroup group,
    int direction,
  ) => db.transaction(() async {
    if (direction != -1 && direction != 1) throw ArgumentError('Bad direction');
    final groups = (await checklistGroups())
        .where((g) => g.taskId == group.taskId)
        .toList();
    final index = groups.indexWhere(
      (g) => g.id == group.id && g.updatedAt == group.updatedAt,
    );
    if (index < 0 ||
        index + direction < 0 ||
        index + direction >= groups.length) {
      throw StateError('Checklist order changed');
    }
    groups.insert(index + direction, groups.removeAt(index));
    final now = DateTime.now().toUtc().toIso8601String();
    for (var i = 0; i < groups.length; i++) {
      await db.customStatement(
        'UPDATE task_checklist_groups SET position=?,updated_at=? WHERE id=?',
        [i, now, groups[i].id],
      );
    }
  });
  Future<LifeTask> addTaskWithComposition(
    TaskDraft parent,
    List<String> checklist,
    List<TaskDraft> subtasks, {
    List<DraftChecklistGroup> groups = const [],
    List<DraftTaskResource> resources = const [],
  }) async {
    _validate(parent);
    for (final title in checklist) {
      if (title.trim().isEmpty) {
        throw ArgumentError('Checklist title is required');
      }
    }
    for (final child in subtasks) {
      _validate(child);
    }
    late LifeTask created;
    await db.transaction(() async {
      created = await addTask(parent);
      for (final title in checklist) {
        await addChecklistItem(created.id, title);
      }
      for (final group in groups) {
        final createdGroup = await addChecklistGroup(created.id, group.title);
        for (final title in group.items) {
          await addChecklistItem(created.id, title, groupId: createdGroup.id);
        }
      }
      for (final child in subtasks) {
        final saved = await addTask(child);
        await _insertParentLink(saved.id, created.id);
      }
      await addDraftResources(created.id, resources);
    });
    return created;
  }

  Future<LifeTask> addSubtaskWithComposition(
    LifeTask parent,
    TaskDraft draft, {
    List<DraftChecklistGroup> groups = const [],
    List<DraftTaskResource> resources = const [],
  }) async {
    return await db.transaction(() async {
      final task = await addSubtask(parent, draft);
      for (final group in groups) {
        final saved = await addChecklistGroup(task.id, group.title);
        for (final title in group.items) {
          await addChecklistItem(task.id, title, groupId: saved.id);
        }
      }
      await addDraftResources(task.id, resources);
      return task;
    });
  }

  Future<Map<String, String>> taskParents() async {
    final rows = await db
        .customSelect('SELECT child_id,parent_id FROM task_parent_links')
        .get();
    return {
      for (final row in rows)
        row.read<String>('child_id'): row.read<String>('parent_id'),
    };
  }

  Future<LifeTask> addSubtask(LifeTask parent, TaskDraft draft) async {
    if (!parent.isOpen) throw StateError('Closed parent cannot add subtasks');
    late LifeTask child;
    await db.transaction(() async {
      final row = await db
          .customSelect(
            '''SELECT 1 FROM tasks WHERE id=?
        AND updated_at=? AND deleted_at IS NULL AND archived_at IS NULL''',
            variables: [
              Variable.withString(parent.id),
              Variable.withString(parent.revision),
            ],
          )
          .getSingleOrNull();
      if (row == null) throw StateError('Parent task changed');
      final ancestor = await db
          .customSelect(
            '''SELECT 1 FROM task_parent_links
        WHERE child_id=?''',
            variables: [Variable.withString(parent.id)],
          )
          .getSingleOrNull();
      if (ancestor != null) {
        throw StateError('Only one level of subtasks is supported');
      }
      child = await addTask(draft);
      await _insertParentLink(child.id, parent.id);
    });
    return child;
  }

  Future<void> _insertParentLink(String childId, String parentId) =>
      db.customStatement(
        'INSERT INTO task_parent_links(child_id,parent_id) VALUES(?,?)',
        [childId, parentId],
      );

  Future<List<TaskChecklistItem>> checklistItems() async {
    final rows = await db.customSelect('''SELECT * FROM task_checklist
      ORDER BY task_id,position,created_at''').get();
    return [
      for (final row in rows)
        TaskChecklistItem(
          id: row.read<String>('id'),
          taskId: row.read<String>('task_id'),
          title: row.read<String>('title'),
          done: row.read<int>('is_done') == 1,
          position: row.read<int>('position'),
          updatedAt: DateTime.parse(row.read<String>('updated_at')),
          groupId: row.readNullable<String>('group_id'),
        ),
    ];
  }

  Future<void> addChecklistItem(
    String taskId,
    String title, {
    String? groupId,
  }) async {
    await _insertChecklistItem(taskId, title, groupId: groupId);
  }

  Future<String> _insertChecklistItem(
    String taskId,
    String title, {
    String? groupId,
    bool done = false,
  }) async {
    final cleaned = title.trim();
    if (cleaned.isEmpty) throw ArgumentError('Checklist title is required');
    final id = _uuid.v4();
    await db.transaction(() async {
      final existing = await db
          .customSelect(
            '''SELECT 1 FROM tasks WHERE id=?
        AND deleted_at IS NULL''',
            variables: [Variable.withString(taskId)],
          )
          .getSingleOrNull();
      if (existing == null) throw StateError('Task is unavailable');
      if (groupId != null &&
          (await db
                  .customSelect(
                    'SELECT 1 FROM task_checklist_groups WHERE id=? AND task_id=?',
                    variables: [
                      Variable.withString(groupId),
                      Variable.withString(taskId),
                    ],
                  )
                  .get())
              .isEmpty) {
        throw StateError('Checklist group is unavailable');
      }
      final position =
          (await db
                  .customSelect(
                    '''SELECT
        COALESCE(MAX(position),-1)+1 AS next FROM task_checklist WHERE task_id=?''',
                    variables: [Variable.withString(taskId)],
                  )
                  .getSingle())
              .read<int>('next');
      final now = DateTime.now().toUtc().toIso8601String();
      await db.customInsert(
        '''INSERT INTO task_checklist
        (id,task_id,title,is_done,position,created_at,updated_at,group_id)
        VALUES(?,?,?,?,?,?,?,?)''',
        variables: [
          Variable.withString(id),
          Variable.withString(taskId),
          Variable.withString(cleaned),
          Variable.withInt(done ? 1 : 0),
          Variable.withInt(position),
          Variable.withString(now),
          Variable.withString(now),
          Variable<String>(groupId),
        ],
      );
    });
    return id;
  }

  Future<void> updateChecklistItem(
    TaskChecklistItem item, {
    String? title,
    bool? done,
  }) async {
    final cleaned = title?.trim();
    if (cleaned != null && cleaned.isEmpty) {
      throw ArgumentError('Checklist title is required');
    }
    final changed = await db.customUpdate(
      '''UPDATE task_checklist
      SET title=?,is_done=?,updated_at=? WHERE id=? AND updated_at=?''',
      variables: [
        Variable.withString(cleaned ?? item.title),
        Variable.withInt((done ?? item.done) ? 1 : 0),
        Variable.withString(DateTime.now().toUtc().toIso8601String()),
        Variable.withString(item.id),
        Variable.withString(item.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (changed != 1) throw StateError('Checklist item changed');
  }

  Future<void> removeChecklistItem(TaskChecklistItem item) async {
    final changed = await db.customUpdate(
      '''DELETE FROM task_checklist
      WHERE id=? AND updated_at=?''',
      variables: [
        Variable.withString(item.id),
        Variable.withString(item.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (changed != 1) throw StateError('Checklist item changed');
  }

  Future<void> moveChecklistItem(TaskChecklistItem item, int direction) async {
    if (direction != -1 && direction != 1) throw ArgumentError('Bad direction');
    await db.transaction(() async {
      final rows = await db
          .customSelect(
            '''SELECT id,updated_at FROM
        task_checklist WHERE task_id=? AND group_id IS ? ORDER BY position,created_at''',
            variables: [
              Variable.withString(item.taskId),
              Variable<String>(item.groupId),
            ],
          )
          .get();
      final index = rows.indexWhere((row) => row.read<String>('id') == item.id);
      final otherIndex = index + direction;
      if (index < 0 ||
          otherIndex < 0 ||
          otherIndex >= rows.length ||
          rows[index].read<String>('updated_at') !=
              item.updatedAt.toUtc().toIso8601String()) {
        throw StateError('Checklist order changed');
      }
      final ids = rows.map((row) => row.read<String>('id')).toList();
      final swapped = ids[index];
      ids[index] = ids[otherIndex];
      ids[otherIndex] = swapped;
      final now = DateTime.now().toUtc().toIso8601String();
      for (var position = 0; position < ids.length; position++) {
        await db.customUpdate(
          '''UPDATE task_checklist SET position=?,
          updated_at=? WHERE id=?''',
          variables: [
            Variable.withInt(position),
            Variable.withString(now),
            Variable.withString(ids[position]),
          ],
        );
      }
    });
  }
}
