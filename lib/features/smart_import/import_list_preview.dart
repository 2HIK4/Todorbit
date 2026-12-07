import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_plan.dart';
import '../shared/app_spacing.dart';
import '../shared/app_task_row.dart';
import 'import_preview_support.dart';

enum _ScheduleFilter { all, scheduled, unscheduled }

enum _IssueFilter { all, errors, warnings, excluded }

enum ImportListAction { edit, inclusion, earlier, later, convert, remove }

enum ImportBulkAction {
  include,
  exclude,
  priority,
  status,
  planDay,
  deadline,
  remove,
}

class ImportListPreview extends StatefulWidget {
  const ImportListPreview({
    super.key,
    required this.plan,
    required this.revision,
    required this.onEdit,
    required this.onAction,
    required this.onBulk,
    required this.onAdd,
    required this.onComplete,
    this.focusIndex,
    required this.onClearFocus,
    this.onBackToIssues,
    required this.busy,
  });
  final ImportPlan plan;
  final int revision;
  final bool busy;
  final int? focusIndex;
  final VoidCallback onClearFocus;
  final VoidCallback? onBackToIssues;
  final ValueChanged<ImportReviewRow> onEdit;
  final void Function(ImportListAction, ImportReviewRow, int?) onAction;
  final void Function(ImportBulkAction, List<ImportReviewRow>) onBulk;
  final ValueChanged<ImportKind> onAdd;
  final void Function(ImportReviewRow, bool) onComplete;

  @override
  State<ImportListPreview> createState() => _ImportListPreviewState();
}

class _ImportListPreviewState extends State<ImportListPreview> {
  final search = TextEditingController();
  final collapsed = <String>{};
  final chosen = <int>{};
  ImportKind? kind;
  _ScheduleFilter scheduling = _ScheduleFilter.all;
  _IssueFilter issues = _IssueFilter.all;
  bool selecting = false;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ImportListPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) chosen.clear();
  }

  void _selection(int index) => setState(() {
    selecting = true;
    if (!chosen.add(index)) chosen.remove(index);
  });

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final byId = {for (final row in plan.rows) row.id: row};
    final diagnostics = <int, List<ImportDiagnostic>>{};
    for (final issue in plan.diagnostics) {
      if (issue.row case final int row) {
        diagnostics.putIfAbsent(row, () => []).add(issue);
      }
    }
    final openTasks = plan.unscheduledTasks.map((row) => row.id).toSet();
    final searchText = search.text.trim().toLowerCase();
    final filtering =
        kind != null ||
        scheduling != _ScheduleFilter.all ||
        issues != _IssueFilter.all ||
        searchText.isNotEmpty ||
        widget.focusIndex != null;
    final children = <int?, List<ImportReviewRow>>{};
    final parentOf = <int, int?>{};
    for (final row in plan.rows) {
      final childOf = switch (row.kind) {
        ImportKind.category => null,
        ImportKind.project => row.text('categoryId'),
        ImportKind.task =>
          row.text('parentId') ??
              row.text('projectId') ??
              row.text('categoryId'),
        ImportKind.event => row.text('projectId') ?? row.text('categoryId'),
        ImportKind.checklist || ImportKind.session => row.text('taskId'),
        ImportKind.checklistItem => row.text('groupId') ?? row.text('taskId'),
      };
      final parent = byId[childOf]?.index;
      final parentIndex = parent == row.index ? null : parent;
      parentOf[row.index] = parentIndex;
      children.putIfAbsent(parentIndex, () => []).add(row);
    }

    bool matches(ImportReviewRow row) {
      if (widget.focusIndex case final int index) return row.index == index;
      if (kind != null && row.kind != kind) return false;
      if (scheduling != _ScheduleFilter.all) {
        if (row.kind != ImportKind.task &&
            row.kind != ImportKind.session &&
            row.kind != ImportKind.event) {
          return false;
        }
        final unscheduled =
            row.kind == ImportKind.task && openTasks.contains(row.id);
        if ((scheduling == _ScheduleFilter.unscheduled) != unscheduled) {
          return false;
        }
      }
      final rowIssues = diagnostics[row.index] ?? const [];
      if (issues == _IssueFilter.errors &&
          !rowIssues.any((d) => d.severity == ImportSeverity.error)) {
        return false;
      }
      if (issues == _IssueFilter.warnings &&
          !rowIssues.any((d) => d.severity == ImportSeverity.warning)) {
        return false;
      }
      if (issues == _IssueFilter.excluded && row.included) return false;
      return searchText.isEmpty ||
          [
            importRowLabel(row, plan),
            row.id,
            row.text('notes') ?? '',
          ].any((value) => value.toLowerCase().contains(searchText));
    }

    final visited = <int>{};
    final rows = <({ImportReviewRow row, int depth})>[];
    void visit(ImportReviewRow row, int depth, bool visible) {
      if (!visited.add(row.index)) return;
      if (visible && matches(row)) {
        rows.add((row: row, depth: depth.clamp(0, 4)));
      }
      for (final child in children[row.index] ?? const []) {
        visit(
          child,
          depth + 1,
          visible && (filtering || !collapsed.contains(row.id)),
        );
      }
    }

    for (final row in children[null] ?? const []) {
      visit(row, 0, true);
    }
    for (final row in plan.rows) {
      visit(row, 0, true);
    }

    final selected = plan.rows
        .where((row) => chosen.contains(row.index))
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.content,
            AppSpacing.gap,
            AppSpacing.content,
            AppSpacing.gap,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Search draft',
                ),
              ),
              const SizedBox(height: AppSpacing.gap),
              Wrap(
                spacing: AppSpacing.gap,
                runSpacing: AppSpacing.small,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  PopupMenuButton<String>(
                    tooltip: 'Filter draft items',
                    icon: Badge(
                      isLabelVisible:
                          kind != null ||
                          scheduling != _ScheduleFilter.all ||
                          issues != _IssueFilter.all,
                      child: const Icon(Icons.filter_list),
                    ),
                    onSelected: (value) => setState(() {
                      if (value == 'clear') {
                        kind = null;
                        scheduling = _ScheduleFilter.all;
                        issues = _IssueFilter.all;
                      }
                      if (value.startsWith('kind.')) {
                        kind = ImportKind.values.byName(value.substring(5));
                      }
                      if (value.startsWith('schedule.')) {
                        scheduling = _ScheduleFilter.values.byName(
                          value.substring(9),
                        );
                      }
                      if (value.startsWith('issue.')) {
                        issues = _IssueFilter.values.byName(value.substring(6));
                      }
                    }),
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'clear',
                        child: Text('Clear filters'),
                      ),
                      const PopupMenuDivider(),
                      for (final item in ImportKind.values)
                        CheckedPopupMenuItem(
                          value: 'kind.${item.name}',
                          checked: kind == item,
                          child: Text(importKindLabel(item)),
                        ),
                      const PopupMenuDivider(),
                      for (final option in _ScheduleFilter.values.where(
                        (item) => item != _ScheduleFilter.all,
                      ))
                        CheckedPopupMenuItem(
                          value: 'schedule.${option.name}',
                          checked: scheduling == option,
                          child: Text(
                            option == _ScheduleFilter.scheduled
                                ? 'Scheduled'
                                : 'Unscheduled',
                          ),
                        ),
                      for (final option in _IssueFilter.values.where(
                        (item) => item != _IssueFilter.all,
                      ))
                        CheckedPopupMenuItem(
                          value: 'issue.${option.name}',
                          checked: issues == option,
                          child: Text(switch (option) {
                            _IssueFilter.errors => 'Blocking errors',
                            _IssueFilter.warnings => 'Warnings',
                            _ => 'Excluded',
                          }),
                        ),
                    ],
                  ),
                  PopupMenuButton<ImportKind>(
                    enabled: !widget.busy,
                    tooltip: 'Add proposed item',
                    onSelected: widget.onAdd,
                    icon: const Icon(Icons.add),
                    itemBuilder: (_) => [
                      for (final item in ImportKind.values)
                        PopupMenuItem(
                          value: item,
                          child: Text(importKindLabel(item)),
                        ),
                    ],
                  ),
                  if (widget.focusIndex != null)
                    ActionChip(
                      onPressed: widget.onClearFocus,
                      avatar: const Icon(Icons.close),
                      label: const Text('Show all items'),
                    ),
                  TextButton(
                    onPressed: () => setState(() {
                      selecting = !selecting;
                      chosen.clear();
                    }),
                    child: Text(selecting ? 'Done selecting' : 'Select'),
                  ),
                  if (selecting) ...[
                    TextButton(
                      onPressed: rows.isEmpty
                          ? null
                          : () => setState(
                              () => chosen.addAll(
                                rows.map((entry) => entry.row.index),
                              ),
                            ),
                      child: const Text('Select shown'),
                    ),
                    PopupMenuButton<ImportBulkAction>(
                      enabled: !widget.busy && selected.isNotEmpty,
                      tooltip: 'Bulk edits',
                      onSelected: (action) => widget.onBulk(action, selected),
                      itemBuilder: (_) => [
                        for (final action in ImportBulkAction.values)
                          PopupMenuItem(
                            value: action,
                            child: Text(switch (action) {
                              ImportBulkAction.include => 'Include selected',
                              ImportBulkAction.exclude => 'Exclude selected',
                              ImportBulkAction.priority => 'Set task priority',
                              ImportBulkAction.status => 'Set task status',
                              ImportBulkAction.planDay =>
                                'Set task planned day',
                              ImportBulkAction.deadline => 'Set task deadline',
                              ImportBulkAction.remove => 'Remove selected',
                            }),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.related,
                          vertical: AppSpacing.content,
                        ),
                        child: Text('Bulk edit (${selected.length})'),
                      ),
                    ),
                  ],
                  if (kind != null ||
                      scheduling != _ScheduleFilter.all ||
                      issues != _IssueFilter.all)
                    Text('${rows.length} matching'),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (widget.focusIndex case final int focusedIdx
            when focusedIdx < plan.rows.length)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.content,
              vertical: AppSpacing.gap,
            ),
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Wrap(
              spacing: AppSpacing.gap,
              runSpacing: AppSpacing.small,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  Icons.filter_alt_outlined,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
                Text(
                  'Focused on "${importRowLabel(plan.rows[focusedIdx], plan)}" — other items are hidden while resolving this issue.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSecondaryContainer,
                  ),
                ),
                if (widget.onBackToIssues != null)
                  FilledButton.tonal(
                    onPressed: widget.onBackToIssues,
                    child: const Text('Back to issues'),
                  ),
                OutlinedButton(
                  onPressed: widget.onClearFocus,
                  child: const Text('Show all items'),
                ),
              ],
            ),
          ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('No proposed items match.'))
              : ListView.builder(
                  key: const PageStorageKey('smart-import-list'),
                  padding: const EdgeInsets.only(bottom: AppSpacing.section),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final entry = rows[index];
                    final row = entry.row;
                    final siblings = children[parentOf[row.index]] ?? const [];
                    final position = siblings.indexOf(row);
                    final rowIssues =
                        diagnostics[row.index] ?? const <ImportDiagnostic>[];
                    final hasChildren = children[row.index]?.isNotEmpty == true;
                    final name = importRowLabel(row, plan);
                    final isTaskRow =
                        row.kind == ImportKind.task &&
                        MediaQuery.sizeOf(context).width >=
                            AppLayout.breakpointSidebar;
                    final selected = chosen.contains(row.index);
                    final schedule =
                        row.kind == ImportKind.session ||
                            row.kind == ImportKind.event
                        ? row.instant('startsAt')?.toLocal()
                        : null;
                    final subtitle = [
                      importKindLabel(row.kind),
                      if (!row.included) 'Excluded',
                      if (row.kind == ImportKind.checklistItem &&
                          row.fields['done'] == true)
                        'Done',
                      if (row.dependencies.isNotEmpty)
                        '${row.dependencies.length} prerequisites',
                      if (schedule != null) localDate(schedule),
                      if (rowIssues.isNotEmpty)
                        importIssueText(rowIssues.first),
                    ].join(' · ');
                    final menu = PopupMenuButton<ImportListAction>(
                      enabled: !widget.busy,
                      tooltip: 'Actions for $name',
                      onSelected: (value) =>
                          widget.onAction(value, row, switch (value) {
                            ImportListAction.earlier =>
                              siblings[position - 1].index,
                            ImportListAction.later =>
                              siblings[position + 1].index,
                            _ => null,
                          }),
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: ImportListAction.edit,
                          child: Text('Edit'),
                        ),
                        PopupMenuItem(
                          value: ImportListAction.inclusion,
                          child: Text(row.included ? 'Exclude' : 'Include'),
                        ),
                        if (position > 0)
                          const PopupMenuItem(
                            value: ImportListAction.earlier,
                            child: Text('Move earlier in draft'),
                          ),
                        if (position + 1 < siblings.length)
                          const PopupMenuItem(
                            value: ImportListAction.later,
                            child: Text('Move later in draft'),
                          ),
                        if (row.kind == ImportKind.checklistItem ||
                            row.kind == ImportKind.task &&
                                row.text('parentId') != null)
                          PopupMenuItem(
                            value: ImportListAction.convert,
                            child: Text(
                              row.kind == ImportKind.task
                                  ? 'Convert to checklist item'
                                  : 'Convert to subtask',
                            ),
                          ),
                        const PopupMenuItem(
                          value: ImportListAction.remove,
                          child: Text('Remove from draft'),
                        ),
                      ],
                    );
                    return Padding(
                      key: ValueKey(row.index),
                      padding: EdgeInsetsDirectional.only(
                        start:
                            AppSpacing.gap +
                            entry.depth *
                                (isTaskRow
                                    ? AppSpacing.related
                                    : AppSpacing.gap),
                        end: AppSpacing.small,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (selecting)
                            Tooltip(
                              message: 'Select $name',
                              child: Checkbox(
                                value: selected,
                                onChanged: (_) => _selection(row.index),
                              ),
                            ),
                          if (hasChildren)
                            IconButton(
                              tooltip: collapsed.contains(row.id)
                                  ? 'Expand $name'
                                  : 'Collapse $name',
                              onPressed: filtering
                                  ? null
                                  : () => setState(() {
                                      if (!collapsed.add(row.id)) {
                                        collapsed.remove(row.id);
                                      }
                                    }),
                              icon: Icon(
                                collapsed.contains(row.id)
                                    ? Icons.chevron_right
                                    : Icons.expand_more,
                              ),
                            ),
                          Expanded(
                            child: isTaskRow
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      AppTaskRow(
                                        task: LifeTask(
                                          id: row.id,
                                          title: name,
                                          notes: row.text('notes') ?? '',
                                          status:
                                              TaskStatus.values
                                                  .where(
                                                    (value) =>
                                                        value.name ==
                                                        row.text('status'),
                                                  )
                                                  .firstOrNull ??
                                              TaskStatus.notStarted,
                                          priority:
                                              (row.fields['priority']
                                                  as int?) ??
                                              0,
                                          scheduledDate: row.text(
                                            'scheduledDay',
                                          ),
                                          deadlineDate: row.text('deadline'),
                                          createdAt: DateTime.utc(2000),
                                          updatedAt: DateTime.utc(2000),
                                        ),
                                        variant: AppTaskRowVariant.desktop,
                                        isSelected: selected,
                                        onTap: widget.busy
                                            ? null
                                            : () => selecting
                                                  ? _selection(row.index)
                                                  : widget.onEdit(row),
                                        onToggleComplete: widget.busy
                                            ? null
                                            : (value) =>
                                                  widget.onComplete(row, value),
                                      ),
                                      if (!row.included ||
                                          rowIssues.isNotEmpty ||
                                          row.dependencies.isNotEmpty)
                                        Padding(
                                          padding:
                                              const EdgeInsetsDirectional.only(
                                                start: AppSpacing.content,
                                                bottom: AppSpacing.small,
                                              ),
                                          child: Text(
                                            subtitle,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelMedium,
                                          ),
                                        ),
                                    ],
                                  )
                                : ListTile(
                                    selected: selected,
                                    leading: Icon(importKindIcon(row.kind)),
                                    title: Text(name),
                                    subtitle: Text(subtitle),
                                    onTap: widget.busy
                                        ? null
                                        : () => selecting
                                              ? _selection(row.index)
                                              : widget.onEdit(row),
                                    onLongPress: () => _selection(row.index),
                                  ),
                          ),
                          menu,
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
