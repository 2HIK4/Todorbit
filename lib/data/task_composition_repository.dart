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

  String defaultChecklistGroupId(String taskId) => _uuid.v5(
    Namespace.url.value,
    'https://todorbit.app/tasks/$taskId/checklist',
  );

  Future<TaskChecklistGroup> nameDefaultChecklist(
    String taskId,
    String title,
  ) => db.transaction(() async {
    await _requireActiveTask(taskId);
    final groups = (await checklistGroups()).where((g) => g.taskId == taskId);
    final id = defaultChecklistGroupId(taskId);
    if (groups.any((g) => g.id == id)) {
      throw StateError('The default checklist changed; reopen it');
    }
    final position = (groups.firstOrNull?.position ?? 1) - 1;
    final now = DateTime.now().toUtc();
    final cleaned = title.trim();
    if (cleaned.isEmpty) throw ArgumentError('Enter a checklist name');
    await db.customStatement(
      'INSERT INTO task_checklist_groups(id,task_id,title,position,created_at,updated_at) VALUES(?,?,?,?,?,?)',
      [
        id,
        taskId,
        cleaned,
        position,
        now.toIso8601String(),
        now.toIso8601String(),
      ],
    );
    final items = await db
        .customSelect(
          'SELECT id,updated_at FROM task_checklist WHERE task_id=? AND group_id IS NULL',
          variables: [Variable.withString(taskId)],
        )
        .get();
    for (final item in items) {
      final revision = _nextTaskRevision(
        DateTime.parse(item.read<String>('updated_at')),
      );
      await db.customStatement(
        'UPDATE task_checklist SET group_id=?,updated_at=? WHERE id=?',
        [id, revision.toIso8601String(), item.read<String>('id')],
      );
    }
    return TaskChecklistGroup(
      id: id,
      taskId: taskId,
      title: cleaned,
      position: position,
      updatedAt: now,
    );
  });

  Future<void> renameChecklistGroup(
    TaskChecklistGroup group,
    String title,
  ) async {
    if (title.trim().isEmpty) throw ArgumentError('Enter a checklist name');
    final changed = await db.customUpdate(
      'UPDATE task_checklist_groups SET title=?,updated_at=? WHERE id=? AND updated_at=?',
      variables: [
        Variable.withString(title.trim()),
        Variable.withString(
          _nextTaskRevision(group.updatedAt).toIso8601String(),
        ),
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
    int direction, {
    bool includeDefault = false,
  }) => db.transaction(() async {
    if (includeDefault) await nameDefaultChecklist(group.taskId, 'Checklist');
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
    for (var i = 0; i < groups.length; i++) {
      if (groups[i].position == i) continue;
      await db.customStatement(
        'UPDATE task_checklist_groups SET position=?,updated_at=? WHERE id=?',
        [
          i,
          _nextTaskRevision(groups[i].updatedAt).toIso8601String(),
          groups[i].id,
        ],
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
      ORDER BY task_id,position,created_at,id''').get();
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
        Variable.withString(
          _nextTaskRevision(item.updatedAt).toIso8601String(),
        ),
        Variable.withString(item.id),
        Variable.withString(item.updatedAt.toUtc().toIso8601String()),
      ],
    );
    if (changed != 1) throw StateError('Checklist item changed');
  }

  Future<({String workspace, String revision})?> _checklistSyncRevision(
    String itemId,
  ) async {
    final row = await db
        .customSelect(
          '''SELECT h.workspace_id,h.visible_revision FROM sync_entity_heads h
         JOIN sync_capture_context c ON c.workspace_id=h.workspace_id
         WHERE c.id=1 AND c.capture_enabled=1 AND h.entity='task_checklist'
         AND h.record_key=json_object('id',?)''',
          variables: [Variable.withString(itemId)],
        )
        .getSingleOrNull();
    return row == null
        ? null
        : (
            workspace: row.read<String>('workspace_id'),
            revision: row.read<String>('visible_revision'),
          );
  }

  Future<DeletedChecklistItem> removeChecklistItem(
    TaskChecklistItem item,
  ) => db.transaction(() async {
    final row = await db
        .customSelect(
          'SELECT created_at FROM task_checklist WHERE id=? AND updated_at=?',
          variables: [
            Variable.withString(item.id),
            Variable.withString(item.updatedAt.toUtc().toIso8601String()),
          ],
        )
        .getSingleOrNull();
    if (row == null) throw StateError('Checklist item changed');
    await db.customStatement('DELETE FROM task_checklist WHERE id=?', [
      item.id,
    ]);
    return DeletedChecklistItem(
      item,
      row.read<String>('created_at'),
      syncRevision: await _checklistSyncRevision(item.id),
    );
  });

  Future<void> restoreChecklistItem(DeletedChecklistItem deletion) =>
      db.transaction(() async {
        final item = deletion.item;
        await _requireActiveTask(item.taskId);
        if (deletion.syncRevision != null &&
            await _checklistSyncRevision(item.id) != deletion.syncRevision) {
          throw StateError('This checklist item changed after it was removed');
        }
        final group = await db
            .customSelect(
              'SELECT id FROM task_checklist_groups WHERE task_id=? AND id=?',
              variables: [
                Variable.withString(item.taskId),
                Variable.withString(
                  item.groupId ?? defaultChecklistGroupId(item.taskId),
                ),
              ],
            )
            .getSingleOrNull();
        if (item.groupId != null && group == null) {
          throw StateError('The original checklist is unavailable');
        }
        // A regular insert journals recreation under the original UUID and
        // fails if another writer has already recreated it.
        await db.customStatement(
          '''INSERT INTO task_checklist
          (id,task_id,title,is_done,position,created_at,updated_at,group_id)
          VALUES(?,?,?,?,?,?,?,?)''',
          [
            item.id,
            item.taskId,
            item.title,
            item.done ? 1 : 0,
            item.position,
            deletion.createdAt,
            _nextTaskRevision(item.updatedAt).toIso8601String(),
            group?.read<String>('id'),
          ],
        );
      });

  Future<void> moveChecklistItem(TaskChecklistItem item, int direction) =>
      _reorderChecklistItem(item, direction: direction);

  Future<void> reorderChecklistItem(
    TaskChecklistItem item,
    TaskChecklistItem target,
  ) => _reorderChecklistItem(item, target: target);

  Future<void> _reorderChecklistItem(
    TaskChecklistItem item, {
    int? direction,
    TaskChecklistItem? target,
  }) => db.transaction(() async {
    if (direction != null && direction != -1 && direction != 1) {
      throw ArgumentError('Bad direction');
    }
    final rows = await db
        .customSelect(
          '''SELECT id,position,updated_at FROM task_checklist
         WHERE task_id=? AND group_id IS ? ORDER BY position,created_at,id''',
          variables: [
            Variable.withString(item.taskId),
            Variable<String>(item.groupId),
          ],
        )
        .get();
    int reviewedIndex(TaskChecklistItem reviewed) => rows.indexWhere(
      (row) =>
          row.read<String>('id') == reviewed.id &&
          row.read<String>('updated_at') ==
              reviewed.updatedAt.toUtc().toIso8601String(),
    );
    final from = reviewedIndex(item);
    final to = target == null ? from + direction! : reviewedIndex(target);
    if (from < 0 || to < 0 || to >= rows.length) {
      throw StateError('Checklist order changed');
    }
    if (from == to) return;

    // Keep open position slots for deleted items so Undo retains their order.
    // Resolve any ties created by independent Sync edits.
    final positions = <int>[];
    for (final row in rows) {
      final position = row.read<int>('position');
      positions.add(
        positions.isNotEmpty && position <= positions.last
            ? positions.last + 1
            : position,
      );
    }
    final ordered = List.of(rows);
    ordered.insert(to, ordered.removeAt(from));
    for (var i = 0; i < ordered.length; i++) {
      final row = ordered[i];
      if (row.read<int>('position') == positions[i]) continue;
      await db.customStatement(
        'UPDATE task_checklist SET position=?,updated_at=? WHERE id=?',
        [
          positions[i],
          _nextTaskRevision(DateTime.parse(row.read<String>('updated_at')))
              .toIso8601String(),
          row.read<String>('id'),
        ],
      );
    }
  });
}
