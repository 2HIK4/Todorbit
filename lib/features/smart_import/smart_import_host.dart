import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;

import '../../app/app_controller.dart';
import '../../app/privacy_manager.dart';
import '../../domain/smart_import/import_document.dart';
import '../../domain/smart_import/todorbit_v1.dart';
import '../../platform/smart_import_files.dart';
import '../shared/app_modal_shell.dart';
import '../shared/app_spacing.dart';
import '../shared/status_snackbar.dart';
import 'smart_import_workspace.dart';

enum SmartImportAction { open, resume, guidance }

String smartImportActionLabel(SmartImportAction action) => switch (action) {
  SmartImportAction.open => 'Open .todorbit file',
  SmartImportAction.resume => 'Resume import draft',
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
      TodorbitFileProblem.version => 'This version needs a compatible Todorbit build. This build reads version 1.',
      TodorbitFileProblem.structure =>
        'The file has an invalid structure. Check the version 1 schema.',
      TodorbitFileProblem.unsupportedField =>
        'The file contains a property that version 1 does not support.',
      TodorbitFileProblem.empty =>
        'Include at least one task or event in the file.',
      TodorbitFileProblem.unavailable =>
        'Todorbit could not read the file. Select it again to renew access.',
      TodorbitFileProblem.multiple => 'Open one .todorbit file at a time.',
      TodorbitFileProblem.interrupted => 'File opening was interrupted. Select the file again when Todorbit is ready.',
    };
    showTransientStatus(context, row == null ? message : 'Item $row. $message');
  }

  Future<void> _guidance() async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final privacy = widget.privacy;
    final route = DialogRoute<void>(
      context: context,
      builder: (context) => const AppModalShell(
        maxWidth: AppLayout.dialogWideWidth,
        child: _SmartImportGuidance(),
      ),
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

class _SmartImportGuidance extends StatefulWidget {
  const _SmartImportGuidance();

  @override
  State<_SmartImportGuidance> createState() => _SmartImportGuidanceState();
}

class _SmartImportGuidanceState extends State<_SmartImportGuidance> {
  static const _resources = {
    'AI instructions': 'AI-INSTRUCTIONS.txt',
    'Protocol': 'SPECIFICATION.md',
    'Schema': 'schemas/todorbit-import-v1.schema.json',
    'Example': 'examples/minimal.todorbit',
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
