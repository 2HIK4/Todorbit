import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_controller.dart';
import '../../data/life_repository.dart';
import '../../domain/task_composition.dart';
import '../../domain/task_view_preferences.dart';
import '../shared/app_motion.dart';
import '../shared/app_spacing.dart';
import '../shared/checklist_entry.dart';
import '../shared/inline_spelling_controller.dart';
import '../shared/settings_history_scope.dart';
import '../shared/status_snackbar.dart';
import '../shared/text_prompt_dialog.dart';
import 'checklist_item_dialog.dart';
import 'composition_text.dart';

Future<String?> _name(
  BuildContext context,
  String title, [
  String initial = '',
]) => showDialog<String>(
  context: context,
  animationStyle: AppMotion.style(context),
  builder: (_) => TextPromptDialog(
    title: title,
    initial: initial,
    save: (value) async {
      if (value.trim().isEmpty) throw ArgumentError('Enter a name');
    },
  ),
);

mixin _ChecklistUndo<T extends StatefulWidget> on State<T> {
  final _history = <({Object? group, Future<void> Function() restore})>[];
  final _historyFocus = FocusNode(debugLabel: 'Checklist history');
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _notice;
  bool _restoring = false;
  bool _noticeVisible = false;

  Widget undoScope(Widget child) => SettingsHistoryScope(
    autofocus: false,
    focusNode: _historyFocus,
    undo: _undo,
    child: child,
  );

  void recordRemoval(Object? group, Future<void> Function() restore) {
    if (!mounted) return;
    _history.add((group: group, restore: restore));
    if (!hasEditableTextFocus) _historyFocus.requestFocus();

    _showUndoNotice();
  }

  void _showUndoNotice() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null || _notice != null) return;
    final desktop = switch (Theme.of(context).platform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => false,
      _ => true,
    };
    final notice = messenger.showSnackBar(
      SnackBar(
        persist: false,
        onVisible: () => _noticeVisible = true,
        content: Text(
          desktop
              ? 'Checklist item removed. Ctrl+Z to undo.'
              : 'Checklist item removed.',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => _undo(fromNotice: true),
        ),
      ),
    );
    _notice = notice;
    notice.closed.then((_) {
      if (identical(_notice, notice)) {
        _notice = null;
        _noticeVisible = false;
      }
    });
  }

  void discardGroupHistory(Object? group) {
    _history.removeWhere((entry) => entry.group == group);
    if (_history.isEmpty && _noticeVisible) _notice?.close();
  }

  Future<void> _undo({bool fromNotice = false}) async {
    if (!mounted || _restoring || _history.isEmpty) return;
    _restoring = true;
    final notice = _notice;
    if (!hasEditableTextFocus) _historyFocus.requestFocus();
    final undo = _history.removeLast();
    try {
      await undo.restore();
      if (!mounted) return;
      if (!fromNotice && _history.isEmpty && _noticeVisible) notice?.close();
      if (fromNotice && notice != null) {
        // SnackBarAction dismisses the current notice after its callback.
        // Re-offer Undo while earlier deletions are still available.
        notice.closed.then((_) {
          if (mounted && _history.isNotEmpty) _showUndoNotice();
        });
      }
    } catch (error) {
      _history.insert(0, undo);
      if (mounted) {
        showTransientStatus(
          context,
          'Could not restore checklist item: $error',
          type: NotificationType.error,
        );
      }
    } finally {
      _restoring = false;
    }
  }

  @override
  void dispose() {
    _historyFocus.dispose();
    super.dispose();
  }
}

class _ChecklistPanel extends StatelessWidget {
  const _ChecklistPanel({
    required super.key,
    required this.title,
    required this.summary,
    required this.count,
    required this.rename,
    required this.add,
    required this.items,
    required this.entry,
    this.up,
    this.down,
    this.remove,
  });

  final String title, summary;
  final int count;
  final Future<void> Function() rename, add;
  final Future<void> Function()? up, down, remove;
  final Widget items, entry;

  Future<void> _remove(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove checklist?'),
        content: Text('Remove $title and its $count items? Subtasks are kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) await remove!();
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: PageStorageKey(key),
    initiallyExpanded: true,
    maintainState: true,
    expansionAnimationStyle: AppMotion.style(context),
    tilePadding: EdgeInsets.zero,
    title: Row(
      children: [
        Expanded(child: Semantics(header: true, child: Text(title))),
        PopupMenuButton<String>(
          tooltip: 'Checklist actions: $title',
          onSelected: (action) async {
            switch (action) {
              case 'rename':
                await rename();
              case 'add':
                await add();
              case 'up':
                await up?.call();
              case 'down':
                await down?.call();
              case 'remove':
                await _remove(context);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
              value: 'rename',
              child: Text('Rename checklist'),
            ),
            const PopupMenuItem(value: 'add', child: Text('Add new checklist')),
            PopupMenuItem(
              value: 'up',
              enabled: up != null,
              child: const Text('Move up'),
            ),
            PopupMenuItem(
              value: 'down',
              enabled: down != null,
              child: const Text('Move down'),
            ),
            if (remove != null)
              const PopupMenuItem(
                value: 'remove',
                child: Text('Remove checklist'),
              ),
          ],
        ),
      ],
    ),
    subtitle: Text(summary),
    children: [
      items,
      entry,
      const SizedBox(height: AppSpacing.related),
    ],
  );
}

class _ChecklistRows extends StatelessWidget {
  const _ChecklistRows({
    required this.count,
    required this.row,
    required this.move,
  });

  final int count;
  final Widget Function(int, Widget?) row;
  final void Function(int, int) move;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Column(
        children: [
          for (var index = 0; index < count; index++) row(index, null),
        ],
      );
    }
    return ReorderableListView.builder(
      itemCount: count,
      shrinkWrap: true,
      primary: false,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      proxyDecorator: (child, _, _) => Material(child: child),
      onReorderItem: move,
      itemBuilder: (context, index) => row(
        index,
        count < 2
            ? null
            : ReorderableDragStartListener(
                index: index,
                child: const Tooltip(
                  message: 'Drag to reorder',
                  child: SizedBox.square(
                    dimension: AppLayout.minTapTarget,
                    child: Icon(Icons.drag_handle, size: 18),
                  ),
                ),
              ),
      ),
    );
  }
}

class ChecklistGroupsSection extends ConsumerStatefulWidget {
  const ChecklistGroupsSection({super.key, required this.taskId});
  final String taskId;

  @override
  ConsumerState<ChecklistGroupsSection> createState() =>
      _ChecklistGroupsSectionState();
}

class _ChecklistGroupsSectionState extends ConsumerState<ChecklistGroupsSection>
    with _ChecklistUndo<ChecklistGroupsSection> {
  AppController get _controller => ref.read(appControllerProvider);
  bool _legacyVisible = false;

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        showTransientStatus(
          context,
          'Checklist could not be changed: $error',
          type: NotificationType.error,
        );
      }
    }
  }

  Future<void> _addGroup() async {
    final title = await _name(context, 'New checklist');
    if (title == null || !mounted) return;
    await _run(() async {
      final controller = _controller;
      await controller.repository.addChecklistGroup(widget.taskId, title);
      await controller.refreshAfterLocalChange();
    });
  }

  Future<void> _edit(TaskChecklistItem item) async {
    final title = await editChecklistItem(
      context,
      title: 'Edit checklist item',
      initialValue: item.title,
      spellCheckEnabled: _controller.taskViewPreferences.spellCheckEnabled,
    );
    if (title == null || !mounted) return;
    await _run(() => _controller.updateChecklistItem(item, title: title));
  }

  Future<void> _delete(TaskChecklistItem item) => _run(() async {
    final controller = _controller;
    await controller.removeChecklistItem(
      item,
      onCommitted: (deletion) {
        recordRemoval(item.groupId, () async {
          await controller.repository.restoreChecklistItem(deletion);
          await _run(controller.refreshAfterLocalChange);
        });
      },
    );
  });

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final items = controller.checklistItems
        .where((i) => i.taskId == widget.taskId)
        .toList();
    final groups = controller.checklistGroups
        .where((g) => g.taskId == widget.taskId)
        .toList();
    final legacy = items.where((i) => i.groupId == null).toList();
    final defaultId = controller.repository.defaultChecklistGroupId(
      widget.taskId,
    );
    final namedDefault = groups.any((g) => g.id == defaultId);
    _legacyVisible =
        legacy.isNotEmpty ||
        groups.isEmpty ||
        (_legacyVisible && !namedDefault);

    Future<void> moveGroup(
      TaskChecklistGroup group,
      int direction, {
      bool includeDefault = false,
    }) => _run(() async {
      await controller.repository.moveChecklistGroup(
        group,
        direction,
        includeDefault: includeDefault,
      );
      await controller.refreshAfterLocalChange();
    });

    Widget panel(
      TaskChecklistGroup? group,
      List<TaskChecklistItem> entries, {
      Future<void> Function()? up,
      Future<void> Function()? down,
    }) {
      final title = group?.title ?? 'Checklist';
      final done = entries.where((item) => item.done).length;
      final count = entries.length;
      return _ChecklistPanel(
        key: ValueKey(
          group?.id ?? (namedDefault ? 'legacy-$defaultId' : defaultId),
        ),
        title: title,
        summary: '$done/$count complete',
        count: count,
        add: _addGroup,
        up: up,
        down: down,
        rename: () async {
          final value = await _name(context, 'Checklist name', title);
          if (value == null || !mounted) return;
          await _run(() async {
            if (group == null) {
              await controller.repository.nameDefaultChecklist(
                widget.taskId,
                value,
              );
            } else {
              await controller.repository.renameChecklistGroup(group, value);
            }
            await controller.refreshAfterLocalChange();
          });
        },
        remove: group == null
            ? null
            : () => _run(() async {
                await controller.repository.removeChecklistGroup(
                  group,
                  entries,
                );
                discardGroupHistory(group.id);
                if (group.id == defaultId) discardGroupHistory(null);
                await controller.refreshAfterLocalChange();
              }),
        items: _ChecklistRows(
          count: count,
          move: (from, to) => _run(
            () => controller.reorderChecklistItem(entries[from], entries[to]),
          ),
          row: (index, dragHandle) {
            final item = entries[index];
            return ChecklistItemRow(
              key: ValueKey(item.id),
              title: item.title,
              display: controller.taskViewPreferences.compositionTextDisplay,
              done: item.done,
              dragHandle: dragHandle,
              onChanged: (value) =>
                  _run(() => controller.updateChecklistItem(item, done: value)),
              onEdit: () => _edit(item),
              onRemove: () => _delete(item),
              onMoveUp: index == 0
                  ? null
                  : () => _run(() => controller.moveChecklistItem(item, -1)),
              onMoveDown: index == count - 1
                  ? null
                  : () => _run(() => controller.moveChecklistItem(item, 1)),
            );
          },
        ),
        entry: _SavedChecklistEntry(
          spellCheckEnabled: controller.taskViewPreferences.spellCheckEnabled,
          onAdd: (text) => controller.addChecklistItem(
            widget.taskId,
            text,
            groupId: group?.id,
          ),
          onError: (error) => showTransientStatus(
            context,
            'Checklist item could not be added: $error',
            type: NotificationType.error,
          ),
        ),
      );
    }

    return undoScope(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_legacyVisible)
            panel(
              null,
              legacy,
              down: groups.isEmpty || namedDefault
                  ? null
                  : () => moveGroup(groups.first, -1, includeDefault: true),
            ),
          for (var i = 0; i < groups.length; i++)
            panel(
              groups[i],
              items.where((item) => item.groupId == groups[i].id).toList(),
              up: i > 0 || (_legacyVisible && !namedDefault)
                  ? () => moveGroup(groups[i], -1, includeDefault: i == 0)
                  : null,
              down: i + 1 < groups.length
                  ? () => moveGroup(groups[i], 1)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _SavedChecklistEntry extends StatefulWidget {
  const _SavedChecklistEntry({
    required this.spellCheckEnabled,
    required this.onAdd,
    required this.onError,
  });
  final bool spellCheckEnabled;
  final Future<void> Function(String) onAdd;
  final ValueChanged<Object> onError;

  @override
  State<_SavedChecklistEntry> createState() => _SavedChecklistEntryState();
}

class _SavedChecklistEntryState extends State<_SavedChecklistEntry> {
  late final _entry = InlineSpellingController(
    enabled: widget.spellCheckEnabled,
  );

  @override
  void didUpdateWidget(covariant _SavedChecklistEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    _entry.enabled = widget.spellCheckEnabled;
  }

  @override
  void dispose() {
    _entry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ChecklistEntry(
    fieldKey: const ValueKey('saved-checklist-entry'),
    controller: _entry,
    tooltip: 'Add checklist item',
    onAdd: () async {
      final text = _entry.text;
      try {
        await widget.onAdd(text.trim());
        if (mounted && _entry.text == text) _entry.clear();
      } catch (error) {
        if (mounted) widget.onError(error);
      }
    },
  );
}

class _DraftItem {
  _DraftItem(this.title);
  String title;
}

class _DraftGroup {
  _DraftGroup(this.title, {required bool spellCheck, this.keepEmpty = true})
    : entry = InlineSpellingController(enabled: spellCheck);
  String title;
  bool keepEmpty;
  final items = <_DraftItem>[];
  final InlineSpellingController entry;
}

class DraftChecklistGroups extends StatefulWidget {
  const DraftChecklistGroups({
    super.key,
    required this.onChanged,
    required this.spellCheckEnabled,
    required this.display,
  });

  final ValueChanged<List<DraftChecklistGroup>> onChanged;
  final bool spellCheckEnabled;
  final CompositionTextDisplay display;

  @override
  State<DraftChecklistGroups> createState() => _DraftChecklistGroupsState();
}

class _DraftChecklistGroupsState extends State<DraftChecklistGroups>
    with _ChecklistUndo<DraftChecklistGroups> {
  late final _groups = [_defaultGroup];

  _DraftGroup get _defaultGroup => _DraftGroup(
    'Checklist',
    spellCheck: widget.spellCheckEnabled,
    keepEmpty: false,
  );

  @override
  void didUpdateWidget(covariant DraftChecklistGroups oldWidget) {
    super.didUpdateWidget(oldWidget);
    for (final group in _groups) {
      group.entry.enabled = widget.spellCheckEnabled;
    }
  }

  @override
  void dispose() {
    for (final group in _groups) {
      group.entry.dispose();
    }
    super.dispose();
  }

  void _publish() {
    widget.onChanged([
      for (final group in _groups)
        if (group.keepEmpty ||
            group.items.isNotEmpty ||
            group.entry.text.trim().isNotEmpty)
          DraftChecklistGroup(group.title, [
            for (final item in group.items) item.title,
            if (group.entry.text.trim().isNotEmpty) group.entry.text.trim(),
          ], identity: group),
    ]);
  }

  void _change(VoidCallback change) {
    setState(change);
    _publish();
  }

  Future<void> _add() async {
    final title = await _name(context, 'New checklist');
    if (title == null || !mounted) return;
    _change(
      () =>
          _groups.add(_DraftGroup(title, spellCheck: widget.spellCheckEnabled)),
    );
  }

  @override
  Widget build(BuildContext context) => undoScope(
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _groups.length; i++) _panel(_groups[i], i),
      ],
    ),
  );

  Widget _panel(_DraftGroup group, int index) {
    final items = group.items;
    final count = items.length;
    void move(int from, int to) =>
        _change(() => items.insert(to, items.removeAt(from)));
    Future<void> moveGroup(int to) async => _change(() {
      group.keepEmpty = _groups[to].keepEmpty = true;
      _groups.insert(to, _groups.removeAt(index));
    });

    return _ChecklistPanel(
      key: ObjectKey(group),
      title: group.title,
      summary: '$count items',
      count: count,
      add: _add,
      rename: () async {
        final title = await _name(context, 'Checklist name', group.title);
        if (title == null || !mounted) return;
        _change(() {
          group.title = title;
          group.keepEmpty = true;
        });
      },
      up: index == 0 ? null : () => moveGroup(index - 1),
      down: index + 1 == _groups.length ? null : () => moveGroup(index + 1),
      remove: !group.keepEmpty
          ? null
          : () async {
              _change(() {
                _groups.remove(group);
                if (_groups.isEmpty) _groups.add(_defaultGroup);
              });
              discardGroupHistory(group);
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => group.entry.dispose(),
              );
            },
      items: _ChecklistRows(
        count: count,
        move: move,
        row: (i, dragHandle) {
          final item = items[i];
          return ChecklistItemRow(
            key: ObjectKey(item),
            title: item.title,
            display: widget.display,
            done: null,
            dragHandle: dragHandle,
            onChanged: (_) {},
            onEdit: () async {
              final title = await editChecklistItem(
                context,
                title: 'Edit checklist item',
                initialValue: item.title,
                spellCheckEnabled: widget.spellCheckEnabled,
              );
              if (title != null && mounted) _change(() => item.title = title);
            },
            onRemove: () {
              final position = items.indexOf(item);
              _change(() => items.removeAt(position));
              recordRemoval(group, () async {
                _change(
                  () => items.insert(position.clamp(0, items.length), item),
                );
              });
            },
            onMoveUp: i == 0 ? null : () => move(i, i - 1),
            onMoveDown: i + 1 == items.length ? null : () => move(i, i + 1),
          );
        },
      ),
      entry: ChecklistEntry(
        fieldKey: const ValueKey('draft-checklist-entry'),
        controller: group.entry,
        tooltip: 'Add draft checklist item',
        onChanged: (_) => _publish(),
        onAdd: () => _change(() {
          items.add(_DraftItem(group.entry.text.trim()));
          group.entry.clear();
        }),
      ),
    );
  }
}

class ChecklistItemRow extends StatelessWidget {
  const ChecklistItemRow({
    super.key,
    required this.title,
    this.display = CompositionTextDisplay.compact,
    required this.done,
    required this.onChanged,
    required this.onEdit,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
    this.dragHandle,
  });

  final String title;
  final CompositionTextDisplay display;
  final bool? done;
  final Widget? dragHandle;
  final ValueChanged<bool> onChanged;
  final VoidCallback onEdit;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      decoration: done == true ? TextDecoration.lineThrough : null,
      color: done == true ? theme.colorScheme.onSurfaceVariant : null,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (done != null)
                Checkbox(
                  value: done,
                  semanticLabel: 'Complete $title',
                  onChanged: (value) => onChanged(value ?? false),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: CompositionText(
                    text: title,
                    display: display,
                    checklist: true,
                    style: style,
                  ),
                ),
              ),
              ?dragHandle,
              PopupMenuButton<String>(
                tooltip: 'Checklist actions for $title',
                onSelected: (action) {
                  switch (action) {
                    case 'edit':
                      onEdit();
                    case 'up':
                      onMoveUp?.call();
                    case 'down':
                      onMoveDown?.call();
                    case 'remove':
                      onRemove();
                  }
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (onMoveUp != null)
                    const PopupMenuItem(value: 'up', child: Text('Move up')),
                  if (onMoveDown != null)
                    const PopupMenuItem(
                      value: 'down',
                      child: Text('Move down'),
                    ),
                  const PopupMenuItem(value: 'remove', child: Text('Remove')),
                ],
                icon: const Icon(Icons.more_vert),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
