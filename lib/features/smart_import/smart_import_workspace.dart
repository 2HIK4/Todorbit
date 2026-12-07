import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../app/app_controller.dart';
import '../../app/privacy_manager.dart';
import '../../app/smart_import/smart_import_controller.dart';
import '../../data/life_repository.dart';
import '../../data/smart_import/import_draft_store.dart';
import '../../domain/models.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/import_draft.dart';
import '../../domain/smart_import/import_plan.dart';
import '../calendar/calendar_models.dart';
import '../shared/app_spacing.dart';
import '../shared/app_theme_tokens.dart';
import '../shared/status_notice.dart';
import 'import_calendar_preview.dart';
import 'import_list_preview.dart';
import 'import_preview_support.dart';
import 'import_row_editor.dart';

/// Foreground entry for parsed source adapters. With no document, resume the
/// profile draft. A supplied document waits for a decision if one is active.
Future<ImportCommitReceipt?> openSmartImportPreview(
  BuildContext context, {
  required AppController app,
  required PrivacyManager privacy,
  ImportDocument? document,
  bool resumeIdenticalDraft = false,
}) async {
  final controller = app.smartImport;
  if (privacy.locked || controller == null) return null;
  final root = Navigator.of(context, rootNavigator: true);
  final nested = GlobalKey<NavigatorState>();
  final revoked = ValueNotifier(false);
  final busy = ValueNotifier(false);
  late final MaterialPageRoute<ImportCommitReceipt> route;

  void requireAccess() {
    if (revoked.value || privacy.locked || !route.isActive) {
      throw const ImportApplyRejected('draft.access_revoked');
    }
  }

  void onLock() {
    if (!privacy.locked || revoked.value) return;
    revoked.value = true;
    scheduleMicrotask(() {
      if (root.mounted && route.isActive) root.removeRoute(route);
    });
  }

  route = MaterialPageRoute(
    builder: (context) => ValueListenableBuilder(
      valueListenable: revoked,
      builder: (context, invalid, _) {
        if (invalid || privacy.locked) return const SizedBox.expand();
        return ValueListenableBuilder(
          valueListenable: busy,
          builder: (context, working, child) =>
              PopScope(canPop: !working, child: child!),
          child: Listener(
            onPointerDown: (_) => privacy.activity(),
            child: Focus(
              onKeyEvent: (_, _) {
                privacy.activity();
                return KeyEventResult.ignored;
              },
              child: NavigatorPopHandler<Object?>(
                onPopWithResult: (_) => nested.currentState?.maybePop(),
                child: Navigator(
                  key: nested,
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (context) => _SmartImportWorkspace(
                      app: app,
                      controller: controller,
                      incoming: document,
                      resumeIdenticalDraft: resumeIdenticalDraft,
                      busy: busy,
                      requireAccess: requireAccess,
                      close: ([receipt]) {
                        requireAccess();
                        if (route.isCurrent) root.pop(receipt);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
  privacy.addListener(onLock);
  try {
    return await root.push(route);
  } finally {
    privacy.removeListener(onLock);
    revoked.value = true;
    // The route can still be animating its exit. Dispose after its subtree.
    unawaited(
      route.completed.whenComplete(() {
        revoked.dispose();
        busy.dispose();
      }),
    );
  }
}

enum _PreviewMode { list, calendar }

class _SmartImportWorkspace extends StatefulWidget {
  const _SmartImportWorkspace({
    required this.app,
    required this.controller,
    required this.incoming,
    required this.resumeIdenticalDraft,
    required this.busy,
    required this.requireAccess,
    required this.close,
  });
  final AppController app;
  final SmartImportController controller;
  final ImportDocument? incoming;
  final bool resumeIdenticalDraft;
  final ValueNotifier<bool> busy;
  final VoidCallback requireAccess;
  final void Function([ImportCommitReceipt?]) close;

  @override
  State<_SmartImportWorkspace> createState() => _SmartImportWorkspaceState();
}

class _SmartImportWorkspaceState extends State<_SmartImportWorkspace> {
  ImportDraftView view = const ImportDraftView(ImportDraftStage.empty);
  late ImportDocument? incoming = widget.incoming;
  late StreamSubscription<ImportDraftView> subscription;
  late int liveRevision = widget.app.stateRevision;
  Timer? liveDebounce;
  _PreviewMode mode = _PreviewMode.list;
  bool calendarUsed = false;
  bool working = false;
  bool damaged = false;
  String? error;
  ImportApplyResult? result;
  int? focusIndex;

  @override
  void initState() {
    super.initState();
    subscription = widget.controller.updates.listen((next) {
      if (mounted) setState(() => view = next);
    });
    widget.app.addListener(_liveChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_run(_restore));
    });
  }

  @override
  void dispose() {
    liveDebounce?.cancel();
    widget.app.removeListener(_liveChanged);
    unawaited(subscription.cancel());
    super.dispose();
  }

  void _liveChanged() {
    liveDebounce?.cancel();
    liveDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted && calendarUsed) {
        setState(() => liveRevision = widget.app.stateRevision);
      }
    });
  }

  bool get _allowed {
    if (!mounted) return false;
    try {
      widget.requireAccess();
      return true;
    } on ImportApplyRejected {
      return false;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (working || !_allowed) return;
    setState(() {
      working = true;
      error = null;
    });
    widget.busy.value = true;
    try {
      await action();
    } catch (failure) {
      if (_allowed) {
        setState(() {
          view = widget.controller.current;
          damaged = failure is ImportDraftDamaged;
          error = switch (failure) {
            ImportDraftDamaged() => 'The local draft could not be read. Try the previous saved copy or discard the unreadable draft.',
            ImportDraftBusy() => 'The draft is busy. Try again shortly.',
            ImportApplyRejected(code: 'confirm.stale_or_invalid') => 'The draft or existing planner changed. Review the current information before applying again.',
            ImportApplyRejected(code: 'confirm.sync_reconciliation') =>
              'Finish the pending Sync recovery, then review the draft again.',
            ImportApplyRejected() => 'Open or review the current draft again.',
            FormatException() => 'This change exceeds a supported draft limit.',
            _ => 'The operation could not finish. Your saved draft and any confirmed result can be checked by reopening.',
          };
        });
      }
    } finally {
      if (_allowed) {
        setState(() {
          working = false;
          view = widget.controller.current;
        });
        widget.busy.value = false;
      }
    }
  }

  Future<void> _restore() async {
    final recovered = await widget.controller.recover();
    if (!_allowed) return;
    damaged = false;
    final source = incoming;
    if (widget.resumeIdenticalDraft &&
        source != null &&
        recovered.draft?.content.sourceDigest ==
            importDigest(source.toRecord())) {
      setState(() => incoming = null);
    }
    if (recovered.stage == ImportDraftStage.empty && incoming != null) {
      await _startIncoming();
    } else if (recovered.stage == ImportDraftStage.editing) {
      await _compare();
    }
  }

  Future<void> _startIncoming() async {
    final source = incoming;
    if (source == null || !_allowed) return;
    await widget.controller.create(source, requireAccess: widget.requireAccess);
    if (!_allowed) return;
    setState(() => incoming = null);
    await _compare();
  }

  Future<void> _compare() async {
    final draft = widget.controller.current.draft;
    if (!_allowed ||
        draft == null ||
        widget.controller.current.stage != ImportDraftStage.editing) {
      return;
    }
    await widget.controller.review(draft.revision);
  }

  Future<bool> _ask(
    String title,
    String message,
    String action, {
    bool destructive = false,
  }) async {
    if (!_allowed) return false;
    return await showDialog<bool>(
              context: context,
              useRootNavigator: false,
              builder: (context) => AlertDialog(
                scrollable: true,
                title: Text(title),
                content: Text(message),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    style: destructive
                        ? FilledButton.styleFrom(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .error,
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onError,
                          )
                        : null,
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(action),
                  ),
                ],
              ),
            ) ==
            true &&
        _allowed;
  }

  Future<void> _discard({bool replace = false}) async {
    if (!await _ask(
      'Discard this draft?',
      'The proposed items and saved draft edits will be cleared from this device.',
      replace ? 'Discard and start new' : 'Discard draft',
      destructive: true,
    )) {
      return;
    }
    await _run(() async {
      if (damaged) {
        await widget.controller.discardDamaged(
          requireAccess: widget.requireAccess,
        );
      } else {
        await widget.controller.discard(requireAccess: widget.requireAccess);
      }
      if (!_allowed) return;
      damaged = false;
      if (replace) {
        await _startIncoming();
      } else {
        setState(() => incoming = null);
      }
    });
  }

  Future<void> _resume({bool previous = false}) => _run(() async {
    await widget.controller.resumeForReview(
      recoverPrevious: previous,
      requireAccess: widget.requireAccess,
    );
    if (!_allowed) return;
    damaged = false;
    await _compare();
  });

  Future<void> _edit(
    ImportDraft draft,
    void Function(ImportDraftEdits) change,
  ) => _run(() async {
    if (widget.controller.current.draft?.id != draft.id) return;
    await widget.controller.edit(
      draft.revision,
      change,
      requireAccess: widget.requireAccess,
    );
    if (!_allowed) return;
    setState(() => focusIndex = null);
    await _compare();
  });

  Future<void> _history(bool undo) => _run(() async {
    final draft = view.draft;
    if (draft == null) return;
    if (undo) {
      await widget.controller.undo(
        draft.revision,
        requireAccess: widget.requireAccess,
      );
    } else {
      await widget.controller.redo(
        draft.revision,
        requireAccess: widget.requireAccess,
      );
    }
    if (_allowed) setState(() => focusIndex = null);
    await _compare();
  });

  Future<void> _editor(
    ImportDraft draft,
    ImportPlan plan, {
    ImportReviewRow? row,
    required ImportKind kind,
    ImportReviewRow? task,
    DateTime? anchor,
  }) async {
    if (!_allowed || working) return;
    final source =
        row?.original ??
        ImportRow(kind, const Uuid().v4(), {
          if (task != null) 'taskId': task.id,
          if (kind == ImportKind.task && anchor != null)
            'scheduledDay': localDate(anchor),
        });
    final dateAnchor = kind == ImportKind.event || kind == ImportKind.session
        ? anchor
        : null;
    final edit = await showImportRowEditor(
      context,
      plan: plan,
      row: source,
      heading: row != null
          ? 'Edit ${importKindLabel(kind).toLowerCase()}'
          : kind == ImportKind.session
          ? 'Schedule work'
          : 'Add ${importKindLabel(kind).toLowerCase()}',
      categories: widget.app.categories,
      projects: widget.app.projects,
      anchor: dateAnchor,
      estimate: task?.fields['estimateMinutes'] as int?,
      index: row?.index,
    );
    if (edit == null || !_allowed) return;
    if (edit.remove && row != null) {
      await _changeInclusion(draft, plan, [row], remove: true);
      return;
    }
    await _edit(draft, (change) {
      if (row == null) {
        change.add(edit.row);
      } else {
        change.replace(row.index, edit.row);
      }
      if (kind == ImportKind.category || kind == ImportKind.project) {
        change.mapDestination(edit.row.id, edit.destination);
      }
    });
  }

  Future<void> _changeInclusion(
    ImportDraft draft,
    ImportPlan plan,
    List<ImportReviewRow> rows, {
    bool include = false,
    bool remove = false,
  }) async {
    final ids = rows.map((row) => row.id).toSet();
    final linked = importRelatedIds(plan, ids, include: include);
    final affected = plan.rows
        .where(
          (row) =>
              linked.contains(row.id) && (remove || row.included != include),
        )
        .toList();
    if (affected.isEmpty) return;
    if (remove || affected.any((row) => !ids.contains(row.id))) {
      final action = remove
          ? 'Remove'
          : include
          ? 'Include'
          : 'Exclude';
      final names = affected
          .take(5)
          .map((row) => importRowLabel(row, plan))
          .join('\n');
      if (!await _ask(
        '$action ${affected.length} draft items?',
        '$names${affected.length > 5 ? '\n…' : ''}\n\nLinked items are included in this action. You can edit their links first.',
        '$action items',
        destructive: remove,
      )) {
        return;
      }
    }
    await _edit(draft, (change) {
      if (remove) {
        final indices = affected.map((row) => row.index).toList()
          ..sort((a, b) => b.compareTo(a));
        for (final index in indices) {
          change.remove(index);
        }
      } else {
        change.include(affected.map((row) => row.id), included: include);
      }
    });
  }

  Future<void> _convert(
    ImportDraft draft,
    ImportPlan plan,
    ImportReviewRow row,
  ) async {
    final original = row.original.fields;
    final tasks = plan.rows.where(
      (item) => item.kind == ImportKind.task && item.included,
    );
    final fromTask = row.kind == ImportKind.task;
    final parentId = row.text(fromTask ? 'parentId' : 'taskId');
    final parent = tasks.where((item) => item.id == parentId).firstOrNull;
    final incomingLink = plan.rows.any(
      (item) =>
          item.index != row.index &&
          importRowLinks(item.original).contains(row.id),
    );
    final allowedFields = fromTask
        ? {'title', 'status', 'parentId'}
        : {'title', 'taskId', 'groupId', 'done'};
    final status = original['status'];
    if (parent == null ||
        parent.text('parentId') != null ||
        !row.included ||
        incomingLink ||
        original.keys.any((key) => !allowedFields.contains(key)) ||
        fromTask &&
            status != null &&
            status != TaskStatus.notStarted.name &&
            status != TaskStatus.completed.name ||
        row.title.isEmpty) {
      setState(
        () => error = 'This item has fields or links that the conversion would lose. Edit those values before converting.',
      );
      return;
    }
    final next = fromTask ? ImportKind.checklistItem : ImportKind.task;
    if (!await _ask(
      'Convert to ${fromTask ? 'checklist item' : 'subtask'}?',
      'The item stays under ${parent.title}. Its title and completion are carried over.',
      'Convert item',
    )) {
      return;
    }
    await _edit(
      draft,
      (change) => change.replace(
        row.index,
        ImportRow(next, row.id, {
          'title': row.title,
          if (fromTask) ...{
            'taskId': parent.id,
            'done': status == TaskStatus.completed.name,
          } else ...{
            'parentId': parent.id,
            'status': row.fields['done'] == true
                ? TaskStatus.completed.name
                : TaskStatus.notStarted.name,
          },
        }),
      ),
    );
  }

  Future<void> _bulk(
    ImportDraft draft,
    ImportPlan plan,
    ImportBulkAction action,
    List<ImportReviewRow> rows,
  ) async {
    if (action == ImportBulkAction.include ||
        action == ImportBulkAction.exclude ||
        action == ImportBulkAction.remove) {
      return _changeInclusion(
        draft,
        plan,
        rows,
        include: action == ImportBulkAction.include,
        remove: action == ImportBulkAction.remove,
      );
    }
    final tasks = rows.where((row) => row.kind == ImportKind.task).toList();
    if (tasks.isEmpty) {
      setState(() => error = 'Select at least one task for this bulk edit.');
      return;
    }
    final String field;
    final Object value;
    switch (action) {
      case ImportBulkAction.priority:
        field = 'priority';
        final priority = await _choose(
          'Priority for ${tasks.length} tasks',
          const {0: 'None', 1: 'Low', 2: 'Medium', 3: 'High'},
        );
        if (priority == null || !_allowed) return;
        value = priority;
      case ImportBulkAction.status:
        field = 'status';
        final status = await _choose('Status for ${tasks.length} tasks', {
          for (final status in TaskStatus.values)
            status.name: switch (status) {
              TaskStatus.notStarted => 'Not started',
              TaskStatus.inProgress => 'In progress',
              TaskStatus.waiting => 'Waiting',
              TaskStatus.onHold => 'On hold',
              TaskStatus.completed => 'Completed',
              TaskStatus.cancelled => 'Cancelled',
            },
        });
        if (status == null || !_allowed) return;
        value = status;
      case ImportBulkAction.planDay:
      case ImportBulkAction.deadline:
        field = action == ImportBulkAction.planDay
            ? 'scheduledDay'
            : 'deadline';
        final date = await showDatePicker(
          context: context,
          useRootNavigator: false,
          helpText:
              'Choose ${action == ImportBulkAction.planDay ? 'planned day' : 'deadline'} for ${tasks.length} tasks',
          firstDate: DateTime(1),
          lastDate: DateTime(9999, 12, 31),
          initialDate: DateTime.now(),
        );
        if (date == null || !_allowed) return;
        value = localDate(date);
      default:
        return;
    }
    await _edit(draft, (change) {
      for (final row in tasks) {
        change.updateFields(row.index, {field: value});
      }
    });
  }

  Future<T?> _choose<T extends Object>(String title, Map<T, String> options) =>
      showDialog<T>(
        context: context,
        useRootNavigator: false,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            for (final option in options.entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, option.key),
                child: Text(option.value),
              ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );

  Future<void> _metadata(ImportDraft draft) async {
    var title = draft.content.document.title;
    var link = draft.content.document.sourceUrl ?? '';
    final changed = await showDialog<({String title, String url})>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('Edit import details'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: title,
              onChanged: (value) => title = value,
              decoration: const InputDecoration(labelText: 'Import title'),
            ),
            const SizedBox(height: AppSpacing.related),
            TextFormField(
              initialValue: link,
              onChanged: (value) => link = value,
              decoration: const InputDecoration(labelText: 'Source link'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, (title: title.trim(), url: link.trim())),
            child: const Text('Save to draft'),
          ),
        ],
      ),
    );
    if (changed == null || !_allowed) return;
    await _edit(
      draft,
      (edits) => edits.updateMetadata(
        title: changed.title,
        sourceUrl: changed.url.isEmpty ? null : changed.url,
      ),
    );
  }

  String? _matchingLiveDestinationId(ImportReviewRow row, ImportPlan plan) {
    if (row.kind == ImportKind.category) {
      return widget.app.categories
          .where((c) => c.name.toLowerCase() == row.title.toLowerCase())
          .firstOrNull
          ?.id;
    }
    if (row.kind == ImportKind.project) {
      final catId = row.text('categoryId');
      final mappedCat = catId == null ? null : plan.content.destinations[catId];
      return widget.app.projects
          .where(
            (p) =>
                p.name == row.title &&
                (mappedCat == null || p.categoryId == mappedCat),
          )
          .firstOrNull
          ?.id;
    }
    return null;
  }

  Future<void> _issues(ImportPlan initialPlan) async {
    if (!_allowed) return;
    final actionResult = await showDialog<({ImportDiagnostic? focus, bool apply})>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setModalState) {
          final currentPlan = view.plan ?? initialPlan;
          final currentDraft = view.draft;
          final errors = currentPlan.diagnostics
              .where((d) => d.severity == ImportSeverity.error)
              .toList();
          final warnings = currentPlan.diagnostics
              .where((d) => d.severity == ImportSeverity.warning)
              .toList();
          final infos = currentPlan.diagnostics
              .where((d) => d.severity == ImportSeverity.info)
              .toList();

          Future<void> resolveInline(Future<void> Function() fn) async {
            await fn();
            if (dialogContext.mounted) setModalState(() {});
          }

          Widget buildIssueCard(ImportDiagnostic issue) {
            final row = issue.row == null ? null : currentPlan.rows[issue.row!];
            final canUseExisting =
                row != null &&
                issue.code == 'destination.name_taken' &&
                currentDraft != null &&
                _matchingLiveDestinationId(row, currentPlan) != null;
            final canExclude =
                row != null &&
                row.included &&
                currentDraft != null &&
                issue.severity != ImportSeverity.info;
            final color = switch (issue.severity) {
              ImportSeverity.error => Theme.of(dialogContext).colorScheme.error,
              ImportSeverity.warning => Theme.of(
                dialogContext,
              ).colorScheme.tertiary,
              ImportSeverity.info => Theme.of(
                dialogContext,
              ).colorScheme.primary,
            };
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: AppSpacing.gap),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: color.withValues(alpha: 0.45)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.related),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          switch (issue.severity) {
                            ImportSeverity.error => Icons.error_outline,
                            ImportSeverity.warning =>
                              Icons.warning_amber_rounded,
                            ImportSeverity.info => Icons.info_outline,
                          },
                          size: 20,
                          color: color,
                        ),
                        const SizedBox(width: AppSpacing.gap),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                importIssueText(issue),
                                style: Theme.of(dialogContext)
                                    .textTheme
                                    .titleSmall,
                              ),
                              if (row != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '${importKindLabel(row.kind)}: ${importRowLabel(row, currentPlan)}',
                                    style: Theme.of(dialogContext)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: Theme.of(dialogContext)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  importIssueDetail(issue),
                                  style: Theme.of(dialogContext)
                                      .textTheme
                                      .bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (row != null || issue.code.startsWith('document.')) ...[
                      const SizedBox(height: AppSpacing.gap),
                      Wrap(
                        spacing: AppSpacing.gap,
                        runSpacing: AppSpacing.small,
                        children: [
                          if (canUseExisting)
                            FilledButton.tonal(
                              onPressed: working
                                  ? null
                                  : () => resolveInline(() async {
                                      final liveId = _matchingLiveDestinationId(
                                        row,
                                        currentPlan,
                                      );
                                      if (liveId == null) return;
                                      await _edit(
                                        currentDraft,
                                        (change) => change.mapDestination(
                                          row.id,
                                          liveId,
                                        ),
                                      );
                                    }),
                              child: const Text('Use existing'),
                            ),
                          if (row != null && currentDraft != null)
                            OutlinedButton(
                              onPressed: working
                                  ? null
                                  : () => resolveInline(() async {
                                      await _editor(
                                        currentDraft,
                                        currentPlan,
                                        row: row,
                                        kind: row.kind,
                                      );
                                    }),
                              child: Text(
                                issue.code == 'destination.name_taken'
                                    ? 'Rename'
                                    : 'Edit item',
                              ),
                            ),
                          if (canExclude)
                            OutlinedButton(
                              onPressed: working
                                  ? null
                                  : () => resolveInline(() async {
                                      await _changeInclusion(
                                        currentDraft,
                                        currentPlan,
                                        [row],
                                        include: false,
                                      );
                                    }),
                              child: Text(
                                issue.code.startsWith('duplicate.')
                                    ? 'Skip duplicate'
                                    : 'Exclude',
                              ),
                            ),
                          if (row != null)
                            TextButton(
                              onPressed: () => Navigator.pop(dialogContext, (
                                focus: issue,
                                apply: false,
                              )),
                              child: const Text('Show in list'),
                            ),
                          if (issue.code.startsWith('document.') &&
                              currentDraft != null)
                            OutlinedButton(
                              onPressed: working
                                  ? null
                                  : () => resolveInline(
                                      () => _metadata(currentDraft),
                                    ),
                              child: const Text('Edit import details'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          }

          return AlertDialog(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Review issues'),
                const SizedBox(height: 4),
                Text(
                  errors.isEmpty
                      ? 'Ready to apply · ${warnings.length} ${warnings.length == 1 ? 'warning' : 'warnings'}'
                      : '${errors.length} blocking ${errors.length == 1 ? 'error' : 'errors'} · ${warnings.length} ${warnings.length == 1 ? 'warning' : 'warnings'}',
                  style: Theme.of(dialogContext).textTheme.bodySmall?.copyWith(
                    color: errors.isEmpty
                        ? Theme.of(dialogContext).colorScheme.primary
                        : Theme.of(dialogContext).colorScheme.error,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: AppLayout.dialogWideWidth,
              child: currentPlan.diagnostics.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: AppSpacing.content,
                      ),
                      child: Text(
                        'All issues are resolved. You can apply this import now.',
                      ),
                    )
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        if (errors.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.gap,
                            ),
                            child: Text(
                              'Blocking errors (${errors.length})',
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .titleSmall,
                            ),
                          ),
                          for (final item in errors) buildIssueCard(item),
                        ],
                        if (warnings.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(
                              top: AppSpacing.gap,
                              bottom: AppSpacing.gap,
                            ),
                            child: Text(
                              'Decisions & warnings (${warnings.length})',
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .titleSmall,
                            ),
                          ),
                          for (final item in warnings) buildIssueCard(item),
                        ],
                        if (infos.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.only(
                              top: AppSpacing.gap,
                              bottom: AppSpacing.gap,
                            ),
                            child: Text(
                              'Notices (${infos.length})',
                              style: Theme.of(dialogContext)
                                  .textTheme
                                  .titleSmall,
                            ),
                          ),
                          for (final item in infos) buildIssueCard(item),
                        ],
                      ],
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Done'),
              ),
              if (currentPlan.canApply)
                FilledButton(
                  onPressed: () =>
                      Navigator.pop(dialogContext, (focus: null, apply: true)),
                  child: const Text('Review and apply'),
                ),
            ],
          );
        },
      ),
    );
    if (actionResult == null || !_allowed) return;
    if (actionResult.apply) {
      await _review();
      return;
    }
    if (actionResult.focus?.row case final int index) {
      setState(() {
        focusIndex = index;
        mode = _PreviewMode.list;
      });
    } else if (actionResult.focus != null && view.draft != null) {
      await _metadata(view.draft!);
    }
  }

  Future<void> _review() async {
    final draft = view.draft;
    if (draft == null || !_allowed || working) return;
    ImportConfirmation? review;
    await _run(() async {
      review = await widget.controller.review(draft.revision);
    });
    if (!mounted || !_allowed || review == null) return;
    final confirmation = review!;
    final plan = confirmation.plan;
    final warnings = plan.diagnostics.where(
      (issue) => issue.severity == ImportSeverity.warning,
    );
    if (!plan.canApply) {
      await _issues(plan);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Apply this import?'),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Apply creates the included items. Existing commitments remain read-only.',
            ),
            const SizedBox(height: AppSpacing.related),
            ..._counts(plan),
            if (plan.capturesSync)
              const Text(
                'The new items will follow this profile’s configured Sync.',
              ),
            if (warnings.isNotEmpty)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Warnings'),
                children: [
                  for (final issue in warnings.take(8))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(importIssueText(issue)),
                      subtitle: issue.row == null
                          ? null
                          : Text(importRowLabel(plan.rows[issue.row!], plan)),
                    ),
                  if (warnings.length > 8)
                    const Text('See all warnings under Issues in the draft.'),
                ],
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back to draft'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Apply import'),
          ),
        ],
      ),
    );
    if (confirmed != true || !_allowed) return;
    await _run(() async {
      final applied = await widget.controller.confirm(
        confirmation,
        requireAccess: widget.requireAccess,
      );
      if (!_allowed) return;
      if (!applied.refreshPending) {
        widget.close(applied.receipt);
      } else {
        setState(() => result = applied);
      }
    });
  }

  List<Widget> _counts(ImportPlan plan) {
    final children = plan.included
        .where(
          (row) => row.kind == ImportKind.task && row.text('parentId') != null,
        )
        .length;
    final rows = plan.creates;
    final errors = plan.diagnostics
        .where((issue) => issue.severity == ImportSeverity.error)
        .length;
    final warnings = plan.diagnostics
        .where(
          (issue) =>
              issue.severity == ImportSeverity.warning &&
              !issue.code.startsWith('duplicate.'),
        )
        .length;
    final duplicates = plan.diagnostics
        .where(
          (issue) =>
              issue.code.startsWith('duplicate.') &&
              issue.severity == ImportSeverity.warning,
        )
        .length;
    return [
      Text(
        '${rows[ImportKind.category] ?? 0} categories · ${rows[ImportKind.project] ?? 0} projects',
      ),
      Text(
        '${(rows[ImportKind.task] ?? 0) - children} tasks · $children subtasks',
      ),
      Text(
        '${rows[ImportKind.checklist] ?? 0} checklists · ${rows[ImportKind.checklistItem] ?? 0} checklist items',
      ),
      Text(
        '${rows[ImportKind.event] ?? 0} events · ${rows[ImportKind.session] ?? 0} work sessions',
      ),
      Text(
        '${plan.skipped} excluded · ${plan.mappedDestinations} existing destinations',
      ),
      Text(
        '$errors errors · $warnings warnings · $duplicates possible duplicates',
      ),
    ];
  }

  Widget _completed(ImportCommitReceipt receipt) {
    final task = receipt.created.values
        .where((item) => item.kind == ImportKind.task)
        .where((item) => widget.app.tasks.any((task) => task.id == item.id))
        .firstOrNull;
    final hasCalendar = receipt.created.values.any(
      (item) =>
          item.kind == ImportKind.event || item.kind == ImportKind.session,
    );
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.content),
      children: [
        StatusNotice(
          title: 'Import applied',
          message: '${receipt.created.length} new records were created.',
        ),
        for (final kind in ImportKind.values)
          if (receipt.created.values.any((item) => item.kind == kind))
            Text(
              '${importKindLabel(kind)} · ${receipt.created.values.where((item) => item.kind == kind).length}',
            ),
        if (result?.refreshPending == true)
          TextButton(
            onPressed: working
                ? null
                : () => _run(() async {
                    await widget.controller.refreshCommitted(receipt);
                    if (_allowed) setState(() => result = null);
                  }),
            child: const Text('Refresh planner'),
          ),
        if (result?.cleanupPending == true || result == null)
          TextButton(
            onPressed: working
                ? null
                : () => _run(() async {
                    await widget.controller.discard(
                      requireAccess: widget.requireAccess,
                    );
                    if (_allowed) {
                      setState(
                        () =>
                            result = ImportApplyResult(receipt, replayed: true),
                      );
                    }
                  }),
            child: const Text('Clear saved draft'),
          ),
        if (incoming != null)
          TextButton(
            onPressed: working
                ? null
                : () => _run(() async {
                    await widget.controller.discard(
                      requireAccess: widget.requireAccess,
                    );
                    if (_allowed) {
                      setState(() => result = null);
                      await _startIncoming();
                    }
                  }),
            child: const Text('Start new draft'),
          ),
        const SizedBox(height: AppSpacing.related),
        Wrap(
          spacing: AppSpacing.gap,
          runSpacing: AppSpacing.gap,
          children: [
            if (task != null)
              FilledButton(
                onPressed: working
                    ? null
                    : () {
                        widget.requireAccess();
                        widget.app.navigate(WorkspaceView.all);
                        widget.app.select(task.id);
                        widget.close(receipt);
                      },
                child: const Text('View imported task'),
              ),
            if (hasCalendar)
              OutlinedButton(
                onPressed: working
                    ? null
                    : () {
                        widget.requireAccess();
                        widget.app.navigate(WorkspaceView.calendar);
                        widget.close(receipt);
                      },
                child: const Text('Open Calendar'),
              ),
            TextButton(
              onPressed: working ? null : () => widget.close(receipt),
              child: const Text('Done'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _statusContent() {
    if (damaged) {
      return Wrap(
        spacing: AppSpacing.gap,
        runSpacing: AppSpacing.gap,
        children: [
          FilledButton(
            onPressed: working ? null : () => _resume(previous: true),
            child: const Text('Try previous copy'),
          ),
          TextButton(
            onPressed: working
                ? null
                : () => _discard(replace: incoming != null),
            child: const Text('Discard unreadable draft'),
          ),
        ],
      );
    }
    if (view.stage == ImportDraftStage.needsReview) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const StatusNotice(
            title: 'Draft needs a new review',
            message: 'Check the current planner before confirming the recovered draft.',
          ),
          Wrap(
            spacing: AppSpacing.gap,
            children: [
              FilledButton(
                onPressed: working ? null : _resume,
                child: const Text('Review recovered draft'),
              ),
              TextButton(
                onPressed: working ? null : _discard,
                child: const Text('Discard draft'),
              ),
            ],
          ),
        ],
      );
    }
    if (view.stage == ImportDraftStage.applying) {
      return const StatusNotice(
        title: 'Applying import',
        message: 'Saving the confirmed changes.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('No active import draft.'),
        if (error != null || incoming != null)
          TextButton(
            onPressed: working ? null : () => _run(_restore),
            child: const Text('Try again'),
          ),
      ],
    );
  }

  String _planSummaryText(ImportPlan plan) {
    final rows = plan.creates;
    final totalTasks = rows[ImportKind.task] ?? 0;
    final subtasks = plan.included
        .where((r) => r.kind == ImportKind.task && r.text('parentId') != null)
        .length;
    final tasks = totalTasks - subtasks;
    final events = rows[ImportKind.event] ?? 0;
    final sessions = rows[ImportKind.session] ?? 0;
    final errors = plan.diagnostics
        .where((d) => d.severity == ImportSeverity.error)
        .length;
    final warnings = plan.diagnostics
        .where((d) => d.severity == ImportSeverity.warning)
        .length;
    final parts = <String>[
      if (tasks > 0) '$tasks new ${tasks == 1 ? 'task' : 'tasks'}',
      if (subtasks > 0) '$subtasks ${subtasks == 1 ? 'subtask' : 'subtasks'}',
      if (events > 0) '$events new ${events == 1 ? 'event' : 'events'}',
      if (sessions > 0) '$sessions ${sessions == 1 ? 'session' : 'sessions'}',
      if (plan.skipped > 0) '${plan.skipped} skipped',
      if (errors > 0)
        '$errors blocking ${errors == 1 ? 'error' : 'errors'}'
      else if (warnings > 0)
        '$warnings ${warnings == 1 ? 'warning' : 'warnings'}'
      else
        'No issues',
    ];
    return parts.join(' · ');
  }

  Widget _buildWorkspaceHeader(
    BuildContext context,
    ImportDraft draft,
    ImportPlan plan,
  ) {
    final tokens = TodorbitThemeTokens.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final errors = plan.diagnostics
        .where((d) => d.severity == ImportSeverity.error)
        .length;
    final warnings = plan.diagnostics
        .where((d) => d.severity == ImportSeverity.warning)
        .length;

    final readinessPill = InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: plan.diagnostics.isEmpty || working ? null : () => _issues(plan),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: errors > 0
              ? tokens.importErrorFill
              : warnings > 0
              ? tokens.importWarningFill
              : tokens.importProposedFill,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: errors > 0
                ? tokens.importErrorAccent
                : warnings > 0
                ? tokens.importWarningAccent
                : tokens.importProposedBorder,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              errors > 0
                  ? Icons.error_outline
                  : warnings > 0
                  ? Icons.warning_amber_rounded
                  : Icons.check_circle_outline,
              size: 14,
              color: errors > 0
                  ? tokens.importErrorAccent
                  : warnings > 0
                  ? tokens.importWarningAccent
                  : tokens.importProposedForeground,
            ),
            const SizedBox(width: 4),
            Text(
              errors > 0
                  ? '$errors blocking'
                  : warnings > 0
                  ? '$warnings ${warnings == 1 ? 'warning' : 'warnings'}'
                  : 'Ready to apply',
              style: textTheme.labelSmall?.copyWith(
                color: errors > 0 || warnings > 0
                    ? scheme.onSurface
                    : tokens.importProposedForeground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      width: double.infinity,
      color: scheme.surfaceContainerLow,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.content,
              vertical: AppSpacing.gap,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: AppSpacing.related,
                runSpacing: AppSpacing.gap,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: AppSpacing.gap,
                    runSpacing: AppSpacing.small,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        working
                            ? 'Draft · Working…'
                            : 'Draft · Saved on this device',
                        style: textTheme.bodySmall,
                      ),
                      readinessPill,
                    ],
                  ),
                  Wrap(
                    spacing: AppSpacing.gap,
                    runSpacing: AppSpacing.small,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final value in _PreviewMode.values)
                        Semantics(
                          identifier: 'smart_import.preview.${value.name}',
                          child: ChoiceChip(
                            showCheckmark: false,
                            avatar: Icon(
                              value == _PreviewMode.list
                                  ? Icons.view_list_outlined
                                  : Icons.calendar_today_outlined,
                              size: 16,
                            ),
                            label: Text(
                              value == _PreviewMode.list ? 'List' : 'Calendar',
                            ),
                            selected: mode == value,
                            onSelected: (_) => setState(() {
                              mode = value;
                              if (value == _PreviewMode.calendar) {
                                calendarUsed = true;
                                liveRevision = widget.app.stateRevision;
                              }
                            }),
                          ),
                        ),
                      IconButton(
                        tooltip: 'Undo draft edit',
                        onPressed: !working && draft.undo.isNotEmpty
                            ? () => _history(true)
                            : null,
                        icon: const Icon(Icons.undo),
                      ),
                      IconButton(
                        tooltip: 'Redo draft edit',
                        onPressed: !working && draft.redo.isNotEmpty
                            ? () => _history(false)
                            : null,
                        icon: const Icon(Icons.redo),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = view.draft;
    final plan = view.plan;
    final editing =
        draft != null &&
        plan != null &&
        view.stage == ImportDraftStage.editing &&
        !damaged;
    final receipt = result?.receipt ?? view.receipt;
    final shortcuts = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () =>
          _history(true),
      const SingleActivator(
        LogicalKeyboardKey.keyZ,
        control: true,
        shift: true,
      ): () =>
          _history(false),
      const SingleActivator(LogicalKeyboardKey.keyY, control: true): () =>
          _history(false),
    };
    Widget workspace = Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close Smart Import',
          onPressed: working ? null : () => widget.close(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Semantics(
          identifier: 'smart_import.workspace',
          child: Text(
            editing && draft.content.document.title.trim().isNotEmpty
                ? draft.content.document.title
                : 'Smart Import',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [
          if (editing)
            PopupMenuButton<String>(
              tooltip: 'Draft actions',
              enabled: !working,
              onSelected: (option) =>
                  option == 'details' ? _metadata(draft) : _discard(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'details',
                  child: Text('Edit import details'),
                ),
                PopupMenuItem(value: 'discard', child: Text('Discard draft')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (working) const LinearProgressIndicator(),
          if (error != null && !damaged)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.content,
              ),
              child: StatusNotice(
                title: 'Import needs attention',
                message: error!,
                error: true,
              ),
            ),
          if (editing) ...[
            _buildWorkspaceHeader(context, draft, plan),
            if (incoming != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.content,
                ),
                child: Wrap(
                  spacing: AppSpacing.gap,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('A draft is already open.'),
                    TextButton(
                      onPressed: working
                          ? null
                          : () => setState(() => incoming = null),
                      child: const Text('Keep this draft'),
                    ),
                    TextButton(
                      onPressed: working ? null : () => _discard(replace: true),
                      child: const Text('Start new draft'),
                    ),
                  ],
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: IndexedStack(
                index: mode.index,
                children: [
                  ImportListPreview(
                    plan: plan,
                    revision: draft.revision,
                    busy: working,
                    focusIndex: focusIndex,
                    onClearFocus: () => setState(() => focusIndex = null),
                    onBackToIssues: () => _issues(plan),
                    onEdit: (row) =>
                        _editor(draft, plan, row: row, kind: row.kind),
                    onAdd: (kind) => _editor(draft, plan, kind: kind),
                    onComplete: (row, complete) => _edit(
                      draft,
                      (change) => change.updateFields(row.index, {
                        'status':
                            (complete
                                    ? TaskStatus.completed
                                    : TaskStatus.notStarted)
                                .name,
                      }),
                    ),
                    onBulk: (action, rows) => _bulk(draft, plan, action, rows),
                    onAction: (action, row, other) {
                      switch (action) {
                        case ImportListAction.edit:
                          _editor(draft, plan, row: row, kind: row.kind);
                        case ImportListAction.inclusion:
                          _changeInclusion(draft, plan, [
                            row,
                          ], include: !row.included);
                        case ImportListAction.earlier:
                        case ImportListAction.later:
                          if (other != null) {
                            _edit(draft, (edit) => edit.move(row.index, other));
                          }
                        case ImportListAction.convert:
                          _convert(draft, plan, row);
                        case ImportListAction.remove:
                          _changeInclusion(draft, plan, [row], remove: true);
                      }
                    },
                  ),
                  if (calendarUsed)
                    ImportCalendarPreview(
                      draft: draft,
                      plan: plan,
                      readExisting: widget.controller.readExisting,
                      firstWeekday: widget.app.firstWeekday,
                      liveRevision: liveRevision,
                      busy: working,
                      enabled: true,
                      active: mode == _PreviewMode.calendar,
                      preferredMode:
                          widget.app.lastCalendarMode ??
                          widget.app.customization.calendarDefaultView,
                      categories: widget.app.categories,
                      onEdit: (row) =>
                          _editor(draft, plan, row: row, kind: row.kind),
                      onAdd: (kind, date) =>
                          _editor(draft, plan, kind: kind, anchor: date),
                      onSchedule: (row, date) => _editor(
                        draft,
                        plan,
                        kind: ImportKind.session,
                        task: row,
                        anchor: date,
                      ),
                      onMove: (ref, start, end) => _move(
                        draft,
                        plan,
                        ref,
                        (edit) => edit.reschedule(ref.index, start, end),
                      ),
                      onMoveDay: (ref, field, date) => _move(
                        draft,
                        plan,
                        ref,
                        (edit) => edit.updateFields(ref.index, {
                          field: localDate(date),
                        }),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                ],
              ),
            ),
          ] else if (receipt != null && !damaged)
            Expanded(child: _completed(receipt))
          else
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.content),
                children: [
                  if (damaged)
                    StatusNotice(
                      title: 'Draft unavailable',
                      message: error ?? 'The saved draft could not be read.',
                      error: true,
                    ),
                  if (!working || view.stage == ImportDraftStage.applying)
                    _statusContent(),
                ],
              ),
            ),
        ],
      ),
      bottomNavigationBar: editing
          ? Material(
              elevation: 2,
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(height: 1),
                    Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1040),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.content,
                            vertical: AppSpacing.related,
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: AppSpacing.related,
                              runSpacing: AppSpacing.gap,
                              children: [
                                Text(
                                  _planSummaryText(plan),
                                  style: Theme.of(context).textTheme.bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w500),
                                ),
                                Wrap(
                                  spacing: AppSpacing.gap,
                                  runSpacing: AppSpacing.small,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (plan.diagnostics.isNotEmpty)
                                      OutlinedButton.icon(
                                        icon: const Icon(
                                          Icons.info_outline,
                                          size: 18,
                                        ),
                                        onPressed: working
                                            ? null
                                            : () => _issues(plan),
                                        label: Text(
                                          'Issues (${plan.diagnostics.where((issue) => issue.severity != ImportSeverity.info).length})',
                                        ),
                                      ),
                                    Semantics(
                                      identifier: 'smart_import.review',
                                      child: FilledButton(
                                        onPressed: working ? null : _review,
                                        child: const Text('Review and apply'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
    // Editors are separate routes. Native text fields keep their own undo.
    workspace = Shortcuts(
      shortcuts: {
        for (final key in shortcuts.keys) key: _ImportHistoryIntent(key),
      },
      child: Actions(
        actions: {_ImportHistoryIntent: _HistoryAction(shortcuts)},
        child: workspace,
      ),
    );
    return workspace;
  }

  Future<void> _move(
    ImportDraft draft,
    ImportPlan plan,
    CalendarDraftRef ref,
    void Function(ImportDraftEdits) command,
  ) {
    if (ref.revision != draft.revision ||
        ref.index < 0 ||
        ref.index >= plan.rows.length ||
        plan.rows[ref.index].id != ref.localId ||
        !plan.rows[ref.index].included) {
      return Future.value();
    }
    return _edit(draft, command);
  }
}

class _ImportHistoryIntent extends Intent {
  const _ImportHistoryIntent(this.key);
  final ShortcutActivator key;
}

class _HistoryAction extends Action<_ImportHistoryIntent> {
  _HistoryAction(this.commands);
  final Map<ShortcutActivator, VoidCallback> commands;

  @override
  bool isEnabled(_ImportHistoryIntent intent) =>
      !(FocusManager.instance.primaryFocus?.context
              ?.findAncestorWidgetOfExactType<EditableText>() !=
          null);

  @override
  Object? invoke(_ImportHistoryIntent intent) {
    commands[intent.key]?.call();
    return null;
  }
}
