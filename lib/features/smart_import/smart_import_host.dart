import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

import '../../app/app_controller.dart';
import '../../app/privacy_manager.dart';
import '../../app/smart_import/smart_import_controller.dart';
import '../../data/life_repository.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/todorbit_v1.dart';
import '../../platform/smart_import_files.dart';
import '../shared/app_modal_shell.dart';
import '../shared/app_spacing.dart';
import '../shared/status_snackbar.dart';
import 'smart_import_workspace.dart';

enum SmartImportAction { open, resume, history, removeByFile, guidance }

String smartImportActionLabel(SmartImportAction action) => switch (action) {
  SmartImportAction.open => 'Open .todorbit file',
  SmartImportAction.resume => 'Resume import draft',
  SmartImportAction.history => 'Import history & rollback',
  SmartImportAction.removeByFile => 'Remove previous import',
  SmartImportAction.guidance => 'Smart Import instructions',
};

Iterable<PopupMenuItem<String>> smartImportMenuItems() sync* {
  for (final action in SmartImportAction.values) {
    yield PopupMenuItem(
      value: 'smart-import:${action.name}',
      child: Text(smartImportActionLabel(action)),
    );
  }
}

void handleSmartImportMenu(BuildContext context, String value) {
  if (!value.startsWith('smart-import:')) return;
  final action = SmartImportAction.values.byName(value.substring(13));
  context.findAncestorStateOfType<_SmartImportHostState>()?.perform(action);
}

/// One foreground intake for the initialized profile and its home route.
class SmartImportHost extends StatefulWidget {
  const SmartImportHost({
    super.key,
    required this.app,
    required this.privacy,
    required this.routes,
    required this.child,
    this.files = const SmartImportFiles(),
  });

  final AppController app;
  final PrivacyManager privacy;
  final RouteObserver<ModalRoute<dynamic>> routes;
  final Widget child;
  final SmartImportFiles files;

  @override
  State<SmartImportHost> createState() => _SmartImportHostState();
}

class _SmartImportHostState extends State<SmartImportHost>
    with WidgetsBindingObserver, RouteAware {
  ModalRoute<dynamic>? _route;
  bool _working = false;
  bool _pending = true;
  bool _scheduled = false;
  bool _overflow = false;
  bool _foreground = true;
  int _access = 0;
  String? _lastExternalDigest;
  final _externalClock = Stopwatch()..start();
  Duration? _lastExternalAt;
  TodorbitFileProblem? _notice;

  @override
  void initState() {
    super.initState();
    final binding = WidgetsBinding.instance;
    _foreground =
        binding.lifecycleState == null ||
        binding.lifecycleState == AppLifecycleState.resumed;
    binding.addObserver(this);
    widget.privacy.addListener(_privacyChanged);
    unawaited(_listen());
  }

  String? _profileIdentity() {
    final backup = widget.app.backupService;
    if (backup == null) return null;
    final dir = backup.databaseFile.parent.path;
    var generation = 'initial';
    try {
      final status = File(path.join(dir, 'restore-status.json'));
      if (status.existsSync()) {
        final decoded = jsonDecode(status.readAsStringSync());
        if (decoded is Map && decoded['openedAt'] is String) {
          generation = DateTime.parse(decoded['openedAt'] as String)
              .toUtc()
              .toIso8601String();
        }
      }
    } catch (_) {
      generation = 'pending';
    }
    return '$dir#$generation';
  }

  Future<void> _listen() async {
    try {
      await widget.files.listen(this, (call) async {
        if (!mounted) return;
        if (call.method == 'available') {
          _pending = true;
          _schedule();
        } else if (call.method == 'overflow') {
          _overflow = true;
          _schedule();
        }
      }, profile: _profileIdentity());
    } on MissingPluginException {
      // Host-side previews can mount without a native bridge.
    } on PlatformException {
      _notice = TodorbitFileProblem.unavailable;
      _schedule();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_route != route) {
      widget.routes.unsubscribe(this);
      _route = route;
      if (route != null) widget.routes.subscribe(this, route);
    }
    _schedule();
  }

  @override
  void dispose() {
    _access++;
    widget.routes.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    widget.privacy.removeListener(_privacyChanged);
    widget.files.stopListening(this);
    super.dispose();
  }

  @override
  void didPopNext() => _schedule();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) _schedule();
  }

  void _privacyChanged() {
    if (widget.privacy.locked) {
      _access++;
    } else {
      _schedule();
    }
  }

  bool get _available =>
      mounted &&
      _foreground &&
      !widget.privacy.locked &&
      _route?.isCurrent == true &&
      widget.app.smartImport != null;

  void _schedule() {
    if (!mounted || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_available || _working) return;
      if (_notice case final problem?) {
        _notice = null;
        _show(problem);
      }
      if (_overflow) {
        _overflow = false;
        _show(TodorbitFileProblem.multiple);
      }
      if (_pending) {
        _pending = false;
        unawaited(
          _perform((stamp) async {
            try {
              final file = await widget.files.take();
              if (file != null) await _open(file, stamp, external: true);
            } finally {
              if (mounted) await widget.files.acknowledge();
            }
          }),
        );
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void perform(SmartImportAction action) {
    if (!_available || _working) return;
    unawaited(
      _perform((stamp) async {
        switch (action) {
          case SmartImportAction.open:
            final file = await widget.files.pick();
            if (file != null) {
              await WidgetsBinding.instance.endOfFrame;
              await _open(file, stamp);
            }
          case SmartImportAction.resume:
            await openSmartImportPreview(
              context,
              app: widget.app,
              privacy: widget.privacy,
            );
          case SmartImportAction.history:
            await _openHistory();
          case SmartImportAction.removeByFile:
            final file = await widget.files.pick();
            if (file != null) {
              await WidgetsBinding.instance.endOfFrame;
              final document = await widget.files.read(file);
              if (!mounted || !_available || stamp != _access) {
                throw const TodorbitFileException(
                  TodorbitFileProblem.interrupted,
                );
              }
              final controller = widget.app.smartImport;
              if (controller != null) {
                final preview = await controller.previewRemoveByFile(document);
                if (mounted && _available) {
                  await _openRollbackPreview(preview);
                }
              }
            }
          case SmartImportAction.guidance:
            await _guidance();
        }
      }),
    );
  }

  Future<void> _perform(Future<void> Function(int access) action) async {
    _working = true;
    final stamp = _access;
    try {
      await action(stamp);
    } on TodorbitFileException catch (error) {
      _report(error.problem, row: error.row);
    } on PlatformException catch (error) {
      _report(switch (error.code) {
        'extension' => TodorbitFileProblem.extension,
        'limit' => TodorbitFileProblem.limit,
        'multiple' => TodorbitFileProblem.multiple,
        _ => TodorbitFileProblem.unavailable,
      });
    } on MissingPluginException {
      // Native delivery is only enabled on supported platforms.
    } on Exception {
      _report(TodorbitFileProblem.unavailable);
    } finally {
      _working = false;
      _schedule();
    }
  }

  Future<void> _open(Object file, int stamp, {bool external = false}) async {
    if (!mounted || !_available || stamp != _access) {
      throw const TodorbitFileException(TodorbitFileProblem.interrupted);
    }
    final document = await widget.files.read(file);
    if (!mounted || !_available || stamp != _access) {
      throw const TodorbitFileException(TodorbitFileProblem.interrupted);
    }
    if (external) {
      final now = _externalClock.elapsed;
      final digest = importDigest(document.toRecord());
      final previous = _lastExternalAt;
      _lastExternalAt = now;
      if (_lastExternalDigest == digest &&
          previous != null &&
          now - previous < const Duration(seconds: 3)) {
        return;
      }
      _lastExternalDigest = digest;
    }
    await openSmartImportPreview(
      context,
      app: widget.app,
      privacy: widget.privacy,
      document: document,
      resumeIdenticalDraft: external,
    );
    if (external) _lastExternalAt = _externalClock.elapsed;
  }

  void _report(TodorbitFileProblem problem, {int? row}) {
    if (!mounted) return;
    if (_available) {
      _show(problem, row: row);
    } else {
      _notice = problem;
    }
  }

  void _show(TodorbitFileProblem problem, {int? row}) {
    final message = switch (problem) {
      TodorbitFileProblem.extension => 'Choose a .todorbit file.',
      TodorbitFileProblem.encoding =>
        'Save the file as valid UTF-8 text and try again.',
      TodorbitFileProblem.json =>
        'The JSON is incomplete or invalid. Validate the file and try again.',
      TodorbitFileProblem.duplicateKey =>
        'The JSON repeats a property. Keep one value for each property.',
      TodorbitFileProblem.limit => 'The file exceeds the Smart Import limits. Split it into smaller imports.',
      TodorbitFileProblem.format =>
        'This file is missing the Todorbit import identifier.',
      TodorbitFileProblem.version => 'This version needs a compatible Todorbit build. This build reads versions 1 and 2.',
      TodorbitFileProblem.structure =>
        'The file has an invalid structure. Check the Todorbit import schema.',
      TodorbitFileProblem.unsupportedField => 'The file contains a property that this protocol version does not support.',
      TodorbitFileProblem.empty =>
        'Include at least one task or event in the file.',
      TodorbitFileProblem.unavailable =>
        'Todorbit could not read the file. Select it again to renew access.',
      TodorbitFileProblem.multiple => 'Open one .todorbit file at a time.',
      TodorbitFileProblem.interrupted => 'File opening was interrupted. Select the file again when Todorbit is ready.',
    };
    showTransientStatus(context, row == null ? message : 'Item $row. $message');
  }

  Future<void> _openHistory() async {
    final controller = widget.app.smartImport;
    if (controller == null) return;
    await _pushModal(
      _SmartImportHistoryModal(
        controller: controller,
        onSelectEntry: (draftId) async {
          final preview = await controller.previewRollback(draftId);
          if (mounted && _available) {
            await _openRollbackPreview(preview);
          }
        },
      ),
    );
  }

  Future<void> _openRollbackPreview(ImportRollbackPreview preview) async {
    final controller = widget.app.smartImport;
    if (controller == null) return;
    await _pushModal(
      _RollbackReviewModal(controller: controller, preview: preview),
    );
  }

  Future<void> _guidance() => _pushModal(const _SmartImportGuidance());

  Future<void> _pushModal(Widget child) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final privacy = widget.privacy;
    final route = DialogRoute<void>(
      context: context,
      builder: (context) =>
          AppModalShell(maxWidth: AppLayout.dialogWideWidth, child: child),
    );
    void closeOnLock() {
      if (privacy.locked) {
        scheduleMicrotask(() {
          if (navigator.mounted && route.isActive) navigator.removeRoute(route);
        });
      }
    }

    privacy.addListener(closeOnLock);
    try {
      await navigator.push(route);
    } finally {
      privacy.removeListener(closeOnLock);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _SmartImportHistoryModal extends StatefulWidget {
  const _SmartImportHistoryModal({
    required this.controller,
    required this.onSelectEntry,
  });

  final SmartImportController controller;
  final Future<void> Function(String draftId) onSelectEntry;

  @override
  State<_SmartImportHistoryModal> createState() =>
      _SmartImportHistoryModalState();
}

class _SmartImportHistoryModalState extends State<_SmartImportHistoryModal> {
  late final Future<List<ImportHistoryEntry>> _history = widget.controller
      .listHistory();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Import history')),
      body: FutureBuilder<List<ImportHistoryEntry>>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Could not load import history.'));
          }
          final entries = snapshot.data ?? const [];
          if (entries.isEmpty) {
            return const Center(child: Text('No previous imports recorded.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(AppSpacing.related),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final date = MaterialLocalizations.of(context)
                  .formatShortDate(entry.committedAt.toLocal());
              return ListTile(
                title: Text(entry.title),
                subtitle: Text(
                  'v${entry.protocolVersion} · $date · '
                  '${entry.activeItems}/${entry.totalItems} active'
                  '${entry.rolledBackAt != null ? ' · Rolled back' : ''}',
                ),
                trailing: OutlinedButton(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await widget.onSelectEntry(entry.draftId);
                  },
                  child: const Text('Review'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _RollbackReviewModal extends StatefulWidget {
  const _RollbackReviewModal({required this.controller, required this.preview});

  final SmartImportController controller;
  final ImportRollbackPreview preview;

  @override
  State<_RollbackReviewModal> createState() => _RollbackReviewModalState();
}

class _RollbackReviewModalState extends State<_RollbackReviewModal> {
  late final Set<String> _selected = {
    for (final item in widget.preview.items)
      if (item.state == ImportRollbackState.exactMatch) item.localId,
  };
  final Set<String> _confirmedProtected = {};
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          preview.fromReceipt ? 'Rollback import' : 'Remove previous import',
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.related),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preview.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.gap),
                Text(
                  '${preview.exactCount} exact · '
                  '${preview.modifiedCount} modified · '
                  '${preview.completedCount} completed · '
                  '${preview.ambiguousCount} ambiguous · '
                  '${preview.conflictCount} conflict'
                  '${preview.unmatchedCount > 0 ? ' · ${preview.unmatchedCount} unmatched' : ''}',
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: preview.items.isEmpty
                ? const Center(
                    child: Text('No matching items available to remove.'),
                  )
                : ListView.builder(
                    itemCount: preview.items.length,
                    itemBuilder: (context, index) {
                      final item = preview.items[index];
                      final canToggle =
                          item.state != ImportRollbackState.alreadyRemoved &&
                          item.state != ImportRollbackState.ambiguous &&
                          item.state != ImportRollbackState.conflict;
                      final checked =
                          _selected.contains(item.localId) &&
                          (!item.protected ||
                              _confirmedProtected.contains(item.localId));
                      return CheckboxListTile(
                        value: checked,
                        onChanged: !canToggle || _submitting
                            ? null
                            : (value) {
                                setState(() {
                                  if (value == true) {
                                    _selected.add(item.localId);
                                    if (item.protected) {
                                      _confirmedProtected.add(item.localId);
                                    }
                                  } else {
                                    _selected.remove(item.localId);
                                    _confirmedProtected.remove(item.localId);
                                  }
                                });
                              },
                        title: Text(item.title),
                        subtitle: Text(
                          '${item.kind.name} · ${item.state.name}'
                          '${item.reason != null ? ' — ${item.reason}' : ''}',
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.related),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: AppSpacing.gap),
                  FilledButton(
                    onPressed: _submitting || _selected.isEmpty
                        ? null
                        : () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Confirm removal?'),
                                content: Text(
                                  'Move ${_selected.length} selected imported '
                                  '${_selected.length == 1 ? 'item' : 'items'} to Trash?',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Remove selected'),
                                  ),
                                ],
                              ),
                            );
                            if (ok != true || !mounted) return;
                            setState(() => _submitting = true);
                            try {
                              final res = await widget.controller
                                  .commitRollback(
                                    preview,
                                    selectedLocalIds: _selected,
                                    confirmedProtectedLocalIds:
                                        _confirmedProtected,
                                  );
                              if (!context.mounted) return;
                              Navigator.pop(context);
                              showTransientStatus(
                                context,
                                'Removed ${res.removedCount} items'
                                '${res.protectedSkippedCount > 0 ? ' (${res.protectedSkippedCount} protected skipped)' : ''}.',
                              );
                            } finally {
                              if (mounted) setState(() => _submitting = false);
                            }
                          },
                    child: const Text('Remove selected'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SmartImportGuidance extends StatefulWidget {
  const _SmartImportGuidance();

  @override
  State<_SmartImportGuidance> createState() => _SmartImportGuidanceState();
}

class _SmartImportGuidanceState extends State<_SmartImportGuidance> {
  static const _resources = {
    'AI instructions': 'AI-INSTRUCTIONS.txt',
    'Protocol': 'SPECIFICATION.md',
    'v2 Schema': 'schemas/todorbit-import-v2.schema.json',
    'v1 Schema': 'schemas/todorbit-import-v1.schema.json',
    'v2 Example': 'examples/v2-features.todorbit',
    'v1 Example': 'examples/minimal.todorbit',
  };
  String _selected = _resources.keys.first;
  late Future<String> _body = _load(_selected);

  Future<String> _load(String name) =>
      rootBundle.loadString('docs/import-protocol/${_resources[name]}');

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Smart Import instructions')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(AppSpacing.related),
          child: Wrap(
            spacing: AppSpacing.gap,
            children: [
              for (final item in _resources.keys)
                ChoiceChip(
                  label: Text(item),
                  selected: _selected == item,
                  onSelected: (_) => setState(() {
                    _selected = item;
                    _body = _load(item);
                  }),
                ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<String>(
            future: _body,
            builder: (context, snapshot) {
              final text = snapshot.data;
              if (snapshot.hasError) {
                return const Center(
                  child: Text('This resource is unavailable.'),
                );
              }
              if (text == null ||
                  snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              return Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.content),
                      child: SelectableText(text),
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.gap),
                      child: FilledButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: text));
                          if (context.mounted) {
                            showTransientStatus(context, 'Copied');
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: Text('Copy ${_selected.toLowerCase()}'),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}
