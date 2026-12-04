import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/update_controller.dart';
import '../shared/app_spacing.dart';
import '../shared/download_size.dart';
import '../shared/scroll_edge_fade.dart';
import '../shared/settings_section.dart';

class UpdateScope extends InheritedNotifier<UpdateController> {
  const UpdateScope({super.key, required super.notifier, required super.child});

  static UpdateController? watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<UpdateScope>()?.notifier;
}

class UpdateDot extends StatelessWidget {
  const UpdateDot({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (UpdateScope.watch(context)?.available != true) return child;
    return Semantics(
      label: 'Software update available',
      child: Badge(
        backgroundColor: Theme.of(context).colorScheme.primary,
        child: child,
      ),
    );
  }
}

class UpdatePanel extends StatelessWidget {
  const UpdatePanel({super.key, this.android = false, this.controller});
  final bool android;
  final UpdateController? controller;

  @override
  Widget build(BuildContext context) {
    final updates = controller ?? UpdateScope.watch(context);
    final content = updates == null
        ? _Unavailable(android: android)
        : ListenableBuilder(
            listenable: updates,
            builder: (context, _) =>
                _UpdateDetails(updates: updates, android: android),
          );
    if (!android) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Software Updates')),
      body: SafeArea(
        top: false,
        child: FadingScrollView(
          padding: const EdgeInsets.all(AppSpacing.section),
          child: content,
        ),
      ),
    );
  }
}

class _Unavailable extends StatefulWidget {
  const _Unavailable({required this.android});
  final bool android;

  @override
  State<_Unavailable> createState() => _UnavailableState();
}

class _UnavailableState extends State<_Unavailable> {
  Future<String?>? version;

  @override
  void initState() {
    super.initState();
    if (!widget.android && Platform.isWindows) {
      version = const MethodChannel('life_manager/window_theme')
          .invokeMethod<String>('getVersion');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.android && appFlavor == 'play') {
      return SettingsSection(
        title: 'Installed version',
        initiallyExpanded: true,
        children: [
          const Text(String.fromEnvironment('FLUTTER_BUILD_NAME')),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: () => launchUrl(
                Uri.https('play.google.com', '/store/apps/details', {
                  'id': 'io.github.hik4.todorbit',
                }),
                mode: LaunchMode.externalApplication,
              ),
              child: const Text('Open Google Play'),
            ),
          ),
        ],
      );
    }
    return FutureBuilder(
      future: version,
      builder: (context, snapshot) => SettingsSection(
        title: 'Installed version',
        initiallyExpanded: true,
        children: [
          Text(
            snapshot.data ??
                const String.fromEnvironment(
                  'FLUTTER_BUILD_NAME',
                  defaultValue: 'Unknown',
                ),
          ),
          const Text('Updates are unavailable in this build.'),
        ],
      ),
    );
  }
}

class _UpdateDetails extends StatelessWidget {
  const _UpdateDetails({required this.updates, required this.android});
  final UpdateController updates;
  final bool android;

  @override
  Widget build(BuildContext context) {
    final phase = updates.phase;
    final release = updates.available ? updates.release : null;
    final total = updates.package?.size ?? 0;
    final status = switch (phase) {
      UpdatePhase.idle => 'Ready to check',
      UpdatePhase.checking => 'Checking for updates…',
      UpdatePhase.current => 'Up to date',
      UpdatePhase.available =>
        release == null ? 'Ready to check' : 'Update available',
      UpdatePhase.downloading => 'Downloading update…',
      UpdatePhase.verifying => 'Verifying update…',
      UpdatePhase.ready =>
        updates.ready ? 'Ready to install' : 'Ready to check',
      UpdatePhase.installing =>
        android ? 'Waiting for Android…' : 'Preparing update…',
      UpdatePhase.offline => 'Offline',
      UpdatePhase.failed => 'Update failed',
    };
    final (label, action) = switch (phase) {
      UpdatePhase.checking ||
      UpdatePhase.downloading ||
      UpdatePhase.verifying ||
      UpdatePhase.installing => (status, null),
      UpdatePhase.failed || UpdatePhase.offline => (
        'Retry',
        updates.ready
            ? updates.install
            : release != null
            ? updates.download
            : updates.check,
      ),
      _ when updates.ready => (
        android ? 'Install update' : 'Restart and update',
        updates.install,
      ),
      _ when release != null => ('Download update', updates.download),
      _ => ('Check for updates', updates.check),
    };
    return SettingsSection(
      title: status,
      initiallyExpanded: true,
      expansionKey: const PageStorageKey<String>('software-update-status'),
      children: [
        Text('Installed version ${updates.device.version}'),
        if (release != null) ...[
          Text('Available version ${release.version}'),
          if (release.notes.trim().isNotEmpty) Text(release.notes),
        ],
        if (total > 0 &&
            (phase == UpdatePhase.downloading ||
                phase == UpdatePhase.verifying)) ...[
          LinearProgressIndicator(
            value: phase == UpdatePhase.verifying
                ? null
                : (updates.received / total).clamp(0, 1),
            semanticsLabel: status,
          ),
          Text(
            '${formatDownloadSize(updates.received)} / ${formatDownloadSize(total)}',
          ),
        ],
        if (updates.message != null)
          Text(switch (updates.message) {
            'Bad state: Finish editing before installing the update.' =>
              'Finish editing, then retry the update.',
            'Bad state: Finish the active session before installing the update.' =>
              'Finish the active session, then retry the update.',
            'Bad state: Finish the backup or restore before installing the update.' =>
              'Wait for the backup or restore to finish, then retry.',
            _ => 'The update could not finish. Retry when you’re ready.',
          }, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: updates.preferences?.automaticDownloads == true,
          title: const Text('Automatic updates'),
          subtitle: Text(
            android
                ? 'Download updates automatically. Android asks before installing.'
                : 'Download automatically and install when you safely close Todorbit.',
          ),
          onChanged: updates.busy || updates.preferences == null
              ? null
              : updates.setAutomatic,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            onPressed: updates.busy || action == null ? null : () => action(),
            child: Text(label),
          ),
        ),
      ],
    );
  }
}
