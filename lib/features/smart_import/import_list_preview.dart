import 'package:flutter/material.dart';

import '../../domain/models.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_plan.dart';
import '../shared/app_spacing.dart';
import '../shared/app_theme_tokens.dart';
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
  static const double _maxDesktopContentWidth = 1040;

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

  Widget _contentFrame(BuildContext context, Widget child) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxDesktopContentWidth),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    final tokens = TodorbitThemeTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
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
    final activeFilterCount =
        (kind != null ? 1 : 0) +
        (scheduling != _ScheduleFilter.all ? 1 : 0) +
        (issues != _IssueFilter.all ? 1 : 0);

    return Column(
      children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
          ),
          child: _contentFrame(
            context,
            LayoutBuilder(
              builder: (context, constraints) {
                final wide =
                    constraints.maxWidth >= AppLayout.breakpointCompact;
                final searchBox = SizedBox(
                  width: wide
                      ? 300
                      : constraints.maxWidth - AppSpacing.content * 2,
                  child: TextField(
                    controller: search,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 18),
                      labelText: 'Search draft',
                      suffixIcon: search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () {
                                search.clear();
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                );
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.content,
                    vertical: AppSpacing.gap,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      spacing: AppSpacing.gap,
                      runSpacing: AppSpacing.gap,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        searchBox,
                        PopupMenuButton<String>(
                          tooltip: 'Filter draft items',
                          onSelected: (value) => setState(() {
                            if (value == 'clear') {
                              kind = null;
                              scheduling = _ScheduleFilter.all;
                              issues = _IssueFilter.all;
                            } else if (value.startsWith('kind.')) {
                              kind = ImportKind.values.byName(
                                value.substring(5),
                              );
                            } else if (value.startsWith('schedule.')) {
                              scheduling = _ScheduleFilter.values.byName(
                                value.substring(9),
                              );
                            } else if (value.startsWith('issue.')) {
                              issues = _IssueFilter.values.byName(
                                value.substring(6),
                              );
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
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: activeFilterCount > 0
                                  ? scheme.secondaryContainer
                                  : scheme.surface,
                              borderRadius: BorderRadius.circular(
                                AppRadius.control,
                              ),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.filter_list, size: 17),
                                const SizedBox(width: 6),
                                Text(
                                  activeFilterCount > 0
                                      ? 'Filter ($activeFilterCount)'
                                      : 'Filter',
                                  style: textTheme.labelLarge,
                                ),
                              ],
                            ),
                          ),
                        ),
                        PopupMenuButton<ImportKind>(
                          enabled: !widget.busy,
                          tooltip: 'Add proposed item',
                          onSelected: widget.onAdd,
                          itemBuilder: (_) => [
                            for (final item in ImportKind.values)
                              PopupMenuItem(
                                value: item,
                                child: Text(importKindLabel(item)),
                              ),
                          ],
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(
                                AppRadius.control,
                              ),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.add, size: 17),
                                const SizedBox(width: 4),
                                Text('Add', style: textTheme.labelLarge),
                              ],
                            ),
                          ),
                        ),
                        if (widget.focusIndex != null)
                          ActionChip(
                            onPressed: widget.onClearFocus,
                            avatar: const Icon(Icons.close, size: 16),
                            label: const Text('Show all items'),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => setState(() {
                            selecting = !selecting;
                            chosen.clear();
                          }),
                          icon: Icon(
                            selecting
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 17,
                          ),
                          label: Text(selecting ? 'Done selecting' : 'Select'),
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
                            onSelected: (action) =>
                                widget.onBulk(action, selected),
                            itemBuilder: (_) => [
                              for (final action in ImportBulkAction.values)
                                PopupMenuItem(
                                  value: action,
                                  child: Text(switch (action) {
                                    ImportBulkAction.include =>
                                      'Include selected',
                                    ImportBulkAction.exclude =>
                                      'Exclude selected',
                                    ImportBulkAction.priority =>
                                      'Set task priority',
                                    ImportBulkAction.status =>
                                      'Set task status',
                                    ImportBulkAction.planDay =>
                                      'Set task planned day',
                                    ImportBulkAction.deadline =>
                                      'Set task deadline',
                                    ImportBulkAction.remove =>
                                      'Remove selected',
                                  }),
                                ),
                            ],
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: selected.isNotEmpty
                                    ? scheme.secondaryContainer
                                    : scheme.surface,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.control,
                                ),
                                border: Border.all(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                              child: Text(
                                'Bulk edit (${selected.length})',
                                style: textTheme.labelLarge,
                              ),
                            ),
                          ),
                        ],
                        if (activeFilterCount > 0 || searchText.isNotEmpty)
                          Text(
                            '${rows.length} matching',
                            style: textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (widget.focusIndex case final int focusedIdx
            when focusedIdx < plan.rows.length)
          Container(
            width: double.infinity,
            color: scheme.secondaryContainer,
            child: _contentFrame(
              context,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.content,
                  vertical: AppSpacing.gap,
                ),
                child: Wrap(
                  spacing: AppSpacing.gap,
                  runSpacing: AppSpacing.small,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.filter_alt_outlined,
                      size: 18,
                      color: scheme.onSecondaryContainer,
                    ),
                    Text(
                      'Focused on "${importRowLabel(plan.rows[focusedIdx], plan)}" — other items are hidden while resolving this issue.',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSecondaryContainer,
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
            ),
          ),
        Expanded(
          child: rows.isEmpty
              ? const Center(child: Text('No proposed items match.'))
              : ListView.builder(
                  key: const PageStorageKey('smart-import-list'),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.gap),
                  itemCount: rows.length,
                  itemBuilder: (context, index) {
                    final entry = rows[index];
                    final row = entry.row;
                    final siblings = children[parentOf[row.index]] ?? const [];
                    final position = siblings.indexOf(row);
                    final rowIssues =
                        diagnostics[row.index] ?? const <ImportDiagnostic>[];
                    final hasChildren = children[row.index]?.isNotEmpty == true;
                    final childCount = children[row.index]?.length ?? 0;
                    final name = importRowLabel(row, plan);
                    final selected = chosen.contains(row.index);

                    return _contentFrame(
                      context,
                      _buildRow(
                        context: context,
                        tokens: tokens,
                        scheme: scheme,
                        textTheme: textTheme,
                        plan: plan,
                        byId: byId,
                        row: row,
                        depth: entry.depth,
                        name: name,
                        selected: selected,
                        hasChildren: hasChildren,
                        childCount: childCount,
                        filtering: filtering,
                        rowIssues: rowIssues,
                        siblings: siblings,
                        position: position,
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildRow({
    required BuildContext context,
    required TodorbitThemeTokens tokens,
    required ColorScheme scheme,
    required TextTheme textTheme,
    required ImportPlan plan,
    required Map<String, ImportReviewRow> byId,
    required ImportReviewRow row,
    required int depth,
    required String name,
    required bool selected,
    required bool hasChildren,
    required int childCount,
    required bool filtering,
    required List<ImportDiagnostic> rowIssues,
    required List<ImportReviewRow> siblings,
    required int position,
  }) {
    final hasError = rowIssues.any((d) => d.severity == ImportSeverity.error);
    final hasWarning = rowIssues.any(
      (d) => d.severity == ImportSeverity.warning,
    );
    final isMappedDest =
        (row.kind == ImportKind.category || row.kind == ImportKind.project) &&
        plan.content.destinations.containsKey(row.id);

    final Color stripeColor;
    final Color surfaceColor;
    final Color borderColor;
    if (!row.included) {
      stripeColor = tokens.importExcludedBorder;
      surfaceColor = tokens.importExcludedFill;
      borderColor = tokens.importExcludedBorder;
    } else if (hasError) {
      stripeColor = tokens.importErrorAccent;
      surfaceColor = tokens.importErrorFill.withValues(alpha: 0.45);
      borderColor = tokens.importErrorAccent;
    } else if (hasWarning) {
      stripeColor = tokens.importWarningAccent;
      surfaceColor = tokens.importWarningFill.withValues(alpha: 0.42);
      borderColor = tokens.importWarningAccent;
    } else if (isMappedDest) {
      stripeColor = tokens.importExistingBorder;
      surfaceColor = tokens.importExistingFill;
      borderColor = tokens.importExistingBorder;
    } else if (row.kind == ImportKind.category) {
      stripeColor = tokens.importProposedAccent;
      surfaceColor = scheme.surfaceContainerHigh;
      borderColor = scheme.outlineVariant;
    } else if (row.kind == ImportKind.project) {
      stripeColor = tokens.importProposedAccent;
      surfaceColor = scheme.surfaceContainer;
      borderColor = scheme.outlineVariant;
    } else {
      stripeColor = tokens.importProposedBorder;
      surfaceColor = tokens.importProposedFill.withValues(alpha: 0.36);
      borderColor = tokens.importProposedBorder.withValues(alpha: 0.65);
    }

    final menu = PopupMenuButton<ImportListAction>(
      enabled: !widget.busy,
      tooltip: 'Actions for $name',
      onSelected: (value) => widget.onAction(value, row, switch (value) {
        ImportListAction.earlier => siblings[position - 1].index,
        ImportListAction.later => siblings[position + 1].index,
        _ => null,
      }),
      itemBuilder: (_) => [
        const PopupMenuItem(value: ImportListAction.edit, child: Text('Edit')),
        PopupMenuItem(
          value: ImportListAction.inclusion,
          child: Text(row.included ? 'Exclude' : 'Include'),
        ),
        if (row.kind == ImportKind.task)
          PopupMenuItem(
            onTap: () => widget.onComplete(
              row,
              row.text('status') != TaskStatus.completed.name,
            ),
            child: Text(
              row.text('status') == TaskStatus.completed.name
                  ? 'Mark not started'
                  : 'Mark completed',
            ),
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
            row.kind == ImportKind.task && row.text('parentId') != null)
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

    final metaChips = _buildMetadataChips(
      context: context,
      tokens: tokens,
      scheme: scheme,
      textTheme: textTheme,
      plan: plan,
      byId: byId,
      row: row,
      isMappedDest: isMappedDest,
      rowIssues: rowIssues,
      childCount: childCount,
    );

    final isContainer =
        row.kind == ImportKind.category || row.kind == ImportKind.project;
    final isSubtask =
        row.kind == ImportKind.task && row.text('parentId') != null;
    final indentPx = depth * 24.0;

    return Padding(
      key: ValueKey(row.index),
      padding: EdgeInsets.only(
        left: AppSpacing.content + indentPx,
        right: AppSpacing.content,
        top: isContainer ? 6 : 2,
        bottom: isContainer ? 4 : 2,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (depth > 0)
              Container(
                width: 2,
                margin: const EdgeInsets.only(right: 10, top: 2, bottom: 2),
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            Expanded(
              child: Material(
                color: selected ? scheme.secondaryContainer : surfaceColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(isContainer ? 10 : 8),
                  side: BorderSide(
                    color: selected ? scheme.primary : borderColor,
                    width: selected || hasError ? 1.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.busy
                      ? null
                      : () => selecting
                            ? _selection(row.index)
                            : widget.onEdit(row),
                  onLongPress: () => _selection(row.index),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(width: 4, color: stripeColor),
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
                          visualDensity: VisualDensity.compact,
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
                            size: 20,
                          ),
                        )
                      else
                        const SizedBox(width: 10),
                      Icon(
                        isSubtask
                            ? Icons.subdirectory_arrow_right
                            : importKindIcon(row.kind),
                        size: isContainer ? 20 : 18,
                        color: !row.included
                            ? scheme.onSurfaceVariant
                            : isMappedDest
                            ? tokens.importExistingForeground
                            : tokens.importProposedAccent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: isContainer ? 10 : 8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    (row.kind == ImportKind.category
                                            ? textTheme.titleSmall
                                            : row.kind == ImportKind.project
                                            ? textTheme.bodyLarge?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              )
                                            : isSubtask
                                            ? textTheme.bodyMedium
                                            : textTheme.bodyLarge?.copyWith(
                                                fontWeight: FontWeight.w500,
                                              ))
                                        ?.copyWith(
                                          color: !row.included
                                              ? scheme.onSurfaceVariant
                                              : scheme.onSurface,
                                          decoration: !row.included
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                              ),
                              if (metaChips.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: metaChips,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      menu,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildMetadataChips({
    required BuildContext context,
    required TodorbitThemeTokens tokens,
    required ColorScheme scheme,
    required TextTheme textTheme,
    required ImportPlan plan,
    required Map<String, ImportReviewRow> byId,
    required ImportReviewRow row,
    required bool isMappedDest,
    required List<ImportDiagnostic> rowIssues,
    required int childCount,
  }) {
    Widget badge({
      required String label,
      IconData? icon,
      Color? fill,
      Color? border,
      Color? textColor,
    }) {
      final fg = textColor ?? scheme.onSurfaceVariant;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: fill ?? scheme.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(5),
          border: border != null ? Border.all(color: border) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 12, color: fg),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final chips = <Widget>[];
    if (!row.included) {
      chips.add(
        badge(
          label: 'Excluded',
          icon: Icons.visibility_off_outlined,
          fill: tokens.importExcludedFill,
          border: tokens.importExcludedBorder,
        ),
      );
    } else if (isMappedDest) {
      chips.add(
        badge(
          label: 'Reusing existing',
          icon: Icons.link,
          fill: tokens.importExistingFill,
          border: tokens.importExistingBorder,
          textColor: tokens.importExistingForeground,
        ),
      );
    } else if (row.kind != ImportKind.category &&
        row.kind != ImportKind.project) {
      chips.add(
        badge(
          label: 'New ${importKindLabel(row.kind).toLowerCase()}',
          icon: Icons.add_circle_outline,
          fill: tokens.importProposedFill,
          border: tokens.importProposedBorder,
          textColor: tokens.importProposedForeground,
        ),
      );
    } else {
      chips.add(
        badge(
          label: 'New ${importKindLabel(row.kind).toLowerCase()}',
          fill: tokens.importProposedFill,
          border: tokens.importProposedBorder,
          textColor: tokens.importProposedForeground,
        ),
      );
    }

    if (childCount > 0 &&
        (row.kind == ImportKind.category ||
            row.kind == ImportKind.project ||
            row.kind == ImportKind.task)) {
      chips.add(
        badge(label: '$childCount ${childCount == 1 ? 'item' : 'items'}'),
      );
    }

    if (row.kind == ImportKind.task) {
      final status = row.text('status');
      if (status != null && status != TaskStatus.notStarted.name) {
        chips.add(
          badge(
            label: switch (status) {
              'inProgress' => 'In progress',
              'waiting' => 'Waiting',
              'onHold' => 'On hold',
              'completed' => 'Completed',
              'cancelled' => 'Cancelled',
              _ => status,
            },
          ),
        );
      }
      final priority = (row.fields['priority'] as int?) ?? 0;
      if (priority > 0) {
        final pColor = tokens.colorForPriority(priority);
        chips.add(
          badge(
            label: switch (priority) {
              3 => 'High',
              2 => 'Medium',
              _ => 'Low',
            },
            icon: Icons.flag,
            textColor: pColor,
          ),
        );
      }
      if (row.text('scheduledDay') case final String day) {
        chips.add(badge(label: 'Planned $day', icon: Icons.event_outlined));
      }
      if (row.text('deadline') case final String due) {
        chips.add(badge(label: 'Due $due', icon: Icons.schedule));
      }
      if (row.fields['recurrence'] is Map) {
        final kindName =
            (row.fields['recurrence'] as Map)['kind']?.toString() ?? 'repeat';
        chips.add(badge(label: 'Repeats $kindName', icon: Icons.repeat));
      }
      if (row.fields['resources'] case final List res when res.isNotEmpty) {
        chips.add(
          badge(
            label: '${res.length} ${res.length == 1 ? 'link' : 'links'}',
            icon: Icons.link,
          ),
        );
      }
      if (row.dependencies.isNotEmpty) {
        final firstDep = byId[row.dependencies.first];
        final firstLabel = firstDep != null
            ? importRowLabel(firstDep, plan)
            : row.dependencies.first;
        final extra = row.dependencies.length > 1
            ? ' (+${row.dependencies.length - 1})'
            : '';
        chips.add(
          badge(
            label: 'After: $firstLabel$extra',
            icon: Icons.account_tree_outlined,
          ),
        );
      }
    } else if (row.kind == ImportKind.event || row.kind == ImportKind.session) {
      if (row.fields['allDay'] == true) {
        chips.add(badge(label: 'All day', icon: Icons.wb_sunny_outlined));
      } else if (row.instant('startsAt')?.toLocal() case final DateTime start) {
        chips.add(badge(label: localDate(start), icon: Icons.schedule));
      }
      if (row.fields['recurrence'] is Map) {
        final kindName =
            (row.fields['recurrence'] as Map)['kind']?.toString() ?? 'repeat';
        chips.add(badge(label: 'Repeats $kindName', icon: Icons.repeat));
      }
    } else if (row.kind == ImportKind.checklistItem &&
        row.fields['done'] == true) {
      chips.add(badge(label: 'Done', icon: Icons.check));
    }

    if (rowIssues.isNotEmpty) {
      final first = rowIssues.first;
      final isErr = first.severity == ImportSeverity.error;
      chips.add(
        badge(
          label: importIssueText(first),
          icon: isErr ? Icons.error_outline : Icons.warning_amber_rounded,
          fill: isErr ? tokens.importErrorFill : tokens.importWarningFill,
          border: isErr ? tokens.importErrorAccent : tokens.importWarningAccent,
          textColor: scheme.onSurface,
        ),
      );
    }

    return chips;
  }
}
