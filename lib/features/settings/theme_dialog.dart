import '../shared/app_modal_shell.dart';
import '../shared/app_motion.dart';
import '../shared/app_section_heading.dart';
import '../shared/app_spacing.dart';
import '../shared/app_theme_tokens.dart';
import '../shared/dialog_action_bar.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:life_manager/features/shared/anchored_select_field.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/color_picker_dialog.dart';
import '../shared/text_prompt_dialog.dart';

import '../../app/app_controller.dart';
import '../../domain/appearance.dart';
import '../../domain/settings_history.dart';
import '../shared/settings_history_scope.dart';
import '../../platform/platform_resource_dialog.dart';
import '../../platform/android/android_platform.dart';
import 'windows_settings_file_dialog.dart';

class ThemeDialog extends ConsumerStatefulWidget {
  const ThemeDialog({super.key, this.chooseImport, this.chooseExport});

  final Future<File?> Function()? chooseImport;
  final Future<File?> Function()? chooseExport;

  @override
  ConsumerState<ThemeDialog> createState() => _ThemeDialogState();
}

class _ThemeDialogState extends ConsumerState<ThemeDialog> {
  final history = SettingsHistory<ThemeCustomization>(
    equal: (a, b) => jsonEncode(a.toJson()) == jsonEncode(b.toJson()),
  );
  bool replaying = false;
  void travel(bool redo) {
    replaying = true;
    setState(() => draft = redo ? history.redo(draft) : history.undo(draft));
    replaying = false;
  }

  @override
  void setState(VoidCallback fn) {
    final before = draft;
    super.setState(() {
      fn();
      if (!replaying) history.record(before, draft);
    });
  }

  bool dark = false;
  bool saving = false;
  late ThemeCustomization draft;
  String? message;

  @override
  void initState() {
    super.initState();
    draft = ref.read(appControllerProvider).customization;
  }

  ThemePalette get palette => dark ? draft.dark : draft.light;
  ThemePalette get defaults => dark ? ThemePalette.dark : ThemePalette.light;

  void update(ThemePalette value) => setState(() {
    draft = dark ? draft.copyWith(dark: value) : draft.copyWith(light: value);
    message = null;
  });

  Future<void> editColor(String key) async {
    final chosen = await showDialog<Color>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (_) => ColorPickerDialog(
        title: _label(key),
        initialColor: palette[key],
        defaultColor: defaults[key],
      ),
    );
    if (chosen != null && mounted) update(palette.withColor(key, chosen));
  }

  Future<String?> askText(
    String title, {
    String initial = '',
    int? maxLength = 60,
  }) async {
    final result = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (_) => TextPromptDialog(
        title: title,
        initial: initial,
        maxLength: maxLength,
      ),
    );
    return result?.trim();
  }

  Future<void> savePreset() async {
    final name = await askText('Save as preset');
    if (!mounted || name == null || name.isEmpty) return;
    if (draft.presets.length >= 30) {
      setState(() => message = 'You can save up to 30 palettes.');
      return;
    }
    if (draft.presets.containsKey(name)) {
      setState(() => message = 'A preset with that name already exists.');
      return;
    }
    setState(
      () => draft = draft.copyWith(presets: {...draft.presets, name: palette}),
    );
  }

  Future<void> transfer(bool import) async {
    if (Platform.isAndroid) {
      Directory? temporary;
      try {
        if (import) {
          final file = await AndroidPlatform.importDocument(
            mime: 'application/json',
          );
          if (file == null) return;
          try {
            if (await file.length() > 65536) {
              throw const FormatException('Theme file is too large');
            }
            final value = ThemeCustomization.fromJson(
              jsonDecode(await file.readAsString()),
            );
            if (mounted) {
              setState(() {
                draft = value;
                message = 'Theme imported. Save changes to apply it.';
              });
            }
          } finally {
            await file.delete();
          }
        } else {
          temporary = await Directory.systemTemp.createTemp('todorbit-theme-');
          final file = File('${temporary.path}/theme.json');
          await file.writeAsString(jsonEncode(draft.toJson()), flush: true);
          final exported = await AndroidPlatform.exportDocument(
            file,
            name: 'Todorbit-theme.json',
            mime: 'application/json',
          );
          if (mounted && exported) setState(() => message = 'Theme exported.');
        }
      } catch (error) {
        if (mounted) setState(() => message = 'Theme file: $error');
      } finally {
        await temporary?.delete(recursive: true);
      }
      return;
    }
    File? file;
    var usedPromptFallback = false;
    try {
      final picker = import
          ? (widget.chooseImport ??
                const WindowsSettingsFileDialog().chooseImport)
          : (widget.chooseExport ??
                const WindowsSettingsFileDialog().chooseExport);
      file = await picker();
    } on MissingPluginException {
      final path = await askText(
        import ? 'Import theme JSON path' : 'Export theme JSON path',
        maxLength: null,
      );
      if (path != null && path.isNotEmpty) {
        file = File(path);
        usedPromptFallback = true;
      }
    } on UnsupportedError {
      final path = await askText(
        import ? 'Import theme JSON path' : 'Export theme JSON path',
        maxLength: null,
      );
      if (path != null && path.isNotEmpty) {
        file = File(path);
        usedPromptFallback = true;
      }
    }
    if (!mounted || file == null) return;
    try {
      if (import) {
        if (await file.length() > 65536) {
          throw const FormatException('Theme file is too large');
        }
        final value = ThemeCustomization.fromJson(
          jsonDecode(await file.readAsString()),
        );
        if (!mounted) return;
        setState(() {
          draft = value;
          message = 'Theme imported. Save changes to apply it.';
        });
      } else {
        if (usedPromptFallback && await file.exists()) {
          throw const FormatException('File already exists');
        }
        await file.writeAsString(
          const JsonEncoder.withIndent('  ').convert(draft.toJson()),
          flush: true,
        );
        if (mounted) setState(() => message = 'Theme exported.');
      }
    } catch (error) {
      if (mounted) setState(() => message = 'Theme file: $error');
    }
  }

  static String _label(String key) => switch (key) {
    'info' => 'Information',
    _ =>
      key
          .replaceAllMapped(RegExp(r'([A-Z])'), (match) => ' ${match[0]}')
          .replaceFirstMapped(RegExp('^.'), (match) => match[0]!.toUpperCase()),
  };

  @override
  Widget build(BuildContext context) {
    final lowContrast = [
      for (final foreground in [
        'primaryText',
        'secondaryText',
        'accent',
        'error',
      ])
        for (final background in ['surface', 'background'])
          if (palette.contrast(foreground, background) < 4.5)
            '${_label(foreground)} on ${_label(background).toLowerCase()}',
    ];
    final mediaSize = MediaQuery.sizeOf(context);
    final compactDialogPadding =
        mediaSize.width < 420 || mediaSize.height < 560;
    final dialogPadding = compactDialogPadding
        ? AppSpacing.content
        : AppSpacing.section;
    final theme = Theme.of(context);
    final dialogBg =
        theme.dialogTheme.backgroundColor ??
        theme.colorScheme.surfaceContainerHigh;
    final previewTokens = TodorbitThemeTokens.fromPalette(
      dark ? Brightness.dark : Brightness.light,
      palette,
    );
    return SettingsHistoryScope(
      undo: () => travel(false),
      redo: () => travel(true),
      child: AppModalShell(
        maxWidth: AppLayout.dialogWideWidth,
        maxHeight: AppLayout.dialogMaxHeight,
        minHeight: 220,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: dialogBg,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  dialogPadding,
                  dialogPadding,
                  dialogPadding,
                  AppSpacing.gap,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Customize Theme',
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Undo setting (Ctrl+Z)',
                      onPressed: history.canUndo ? () => travel(false) : null,
                      icon: const Icon(Icons.undo),
                    ),
                    IconButton(
                      tooltip: 'Redo setting (Ctrl+Shift+Z)',
                      onPressed: history.canRedo ? () => travel(true) : null,
                      icon: const Icon(Icons.redo),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ClipRect(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    dialogPadding,
                    AppSpacing.gap,
                    dialogPadding,
                    AppSpacing.section,
                  ),
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) =>
                          constraints.maxWidth <
                              360 * MediaQuery.textScalerOf(context).scale(1)
                          ? AnchoredSelectField<bool>(
                              initialValue: dark,
                              decoration: const InputDecoration(
                                labelText: 'Palette',
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: false,
                                  child: Text('Light Mode'),
                                ),
                                DropdownMenuItem(
                                  value: true,
                                  child: Text('Dark Mode'),
                                ),
                              ],
                              onChanged: (value) {
                                if (value != null) setState(() => dark = value);
                              },
                            )
                          : SegmentedButton<bool>(
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(
                                  value: false,
                                  label: Text('Light Mode'),
                                ),
                                ButtonSegment(
                                  value: true,
                                  label: Text('Dark Mode'),
                                ),
                              ],
                              selected: {dark},
                              onSelectionChanged: (value) =>
                                  setState(() => dark = value.first),
                            ),
                    ),
                    const SizedBox(height: 12),
                    const AppSectionHeading('Palettes'),
                    if (dark)
                      AnchoredSelectField<ThemePalette>(
                        decoration: const InputDecoration(
                          labelText: 'Dark palette preset',
                        ),
                        isExpanded: true,
                        initialValue: ThemePalette.darkPresets.values
                            .where(
                              (candidate) =>
                                  mapEquals(candidate.colors, palette.colors),
                            )
                            .firstOrNull,
                        onChanged: (candidate) {
                          if (candidate != null) update(candidate);
                        },
                        items: [
                          for (final entry in ThemePalette.darkPresets.entries)
                            DropdownMenuItem(
                              value: entry.value,
                              child: Text(entry.key),
                            ),
                        ],
                      ),
                    Wrap(
                      spacing: AppSpacing.gap,
                      children: [
                        if (!dark) ...[
                          TextButton(
                            onPressed: () => update(defaults),
                            child: const Text('Use Todorbit'),
                          ),
                          TextButton(
                            onPressed: () => update(ThemePalette.ocean),
                            child: const Text('Use Ocean'),
                          ),
                        ],
                        TextButton(
                          onPressed: () => setState(() {
                            draft = draft.copyWith(
                              light: ThemePalette.light,
                              dark: ThemePalette.dark,
                            );
                            message = null;
                          }),
                          child: const Text('Reset both palettes'),
                        ),
                      ],
                    ),
                    if (lowContrast.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(AppSpacing.gap),
                        child: Text(
                          'Below 4.5:1 contrast: ${lowContrast.join(', ')}.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.error,
                              ),
                        ),
                      ),
                    const AppSectionHeading('Colors'),
                    for (final key in ThemePalette.keys)
                      ListTile(
                        dense: true,
                        title: Text(_label(key)),
                        subtitle: Text(palette.toJson()[key]!),
                        trailing: CircleAvatar(
                          radius: 16,
                          backgroundColor: palette[key],
                        ),
                        onTap: () => editColor(key),
                      ),
                    const Divider(),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: palette['surface'],
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: palette['border']),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              color: palette['accent'],
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Preview task',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: palette['primaryText'],
                                    ),
                                  ),
                                  Text(
                                    'Planned today',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: palette['secondaryText'],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.gap),
                    DecoratedBox(
                      key: const ValueKey('theme-info-preview-card'),
                      decoration: BoxDecoration(
                        color: previewTokens.importProposedFill,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: previewTokens.importProposedBorder,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              color: previewTokens.importProposedAccent,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Information preview',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      color: previewTokens
                                          .importProposedForeground,
                                    ),
                                  ),
                                  Text(
                                    'Proposed Smart Import items and informational notices',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: previewTokens
                                          .importProposedForeground,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const AppSectionHeading('Saved palettes'),
                    TextButton(
                      onPressed: savePreset,
                      child: const Text('Save as preset'),
                    ),
                    for (final entry in draft.presets.entries)
                      ListTile(
                        title: Text(entry.key),
                        onTap: () => update(entry.value),
                        trailing: PopupMenuButton<String>(
                          onSelected: (action) async {
                            if (action == 'duplicate' &&
                                draft.presets.length >= 30) {
                              setState(
                                () =>
                                    message = 'You can save up to 30 palettes.',
                              );
                              return;
                            }
                            if (action == 'delete') {
                              setState(() {
                                final next = {...draft.presets}
                                  ..remove(entry.key);
                                draft = draft.copyWith(presets: next);
                              });
                            } else if (action == 'rename' ||
                                action == 'duplicate') {
                              final name = await askText(
                                action == 'rename'
                                    ? 'Rename preset'
                                    : 'Duplicate preset',
                                initial: action == 'rename'
                                    ? entry.key
                                    : '${entry.key} copy',
                              );
                              if (!mounted || name == null || name.isEmpty) {
                                return;
                              }
                              if (name == entry.key && action == 'rename') {
                                return;
                              }
                              if (draft.presets.containsKey(name)) {
                                setState(
                                  () => message =
                                      'A preset with that name already exists.',
                                );
                                return;
                              }
                              setState(() {
                                final next = {...draft.presets};
                                if (action == 'rename') next.remove(entry.key);
                                next[name] = entry.value;
                                draft = draft.copyWith(presets: next);
                              });
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'duplicate',
                              child: Text('Duplicate'),
                            ),
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton(
                          onPressed: () => transfer(true),
                          child: const Text('Import JSON'),
                        ),
                        TextButton(
                          onPressed: () => transfer(false),
                          child: const Text('Export JSON'),
                        ),
                      ],
                    ),

                    if (draft.author != null)
                      ListTile(
                        dense: true,
                        title: Text('Theme by ${draft.author}'),
                        trailing: draft.authorProfile == null
                            ? null
                            : const Icon(Icons.open_in_new),
                        onTap: draft.authorProfile == null
                            ? null
                            : () async {
                                try {
                                  await const WindowsResourceDialog().open(
                                    draft.authorProfile.toString(),
                                  );
                                } catch (error) {
                                  setState(
                                    () => message =
                                        'Could not open profile: $error',
                                  );
                                }
                              },
                      ),
                    const Divider(),
                    if (!Platform.isAndroid)
                      SwitchListTile(
                        title: const Text('Compact task and control spacing'),
                        value: draft.compact,
                        onChanged: (value) => setState(
                          () => draft = draft.copyWith(compact: value),
                        ),
                      ),
                    ListTile(
                      title: Text(
                        'Text scale · ${(draft.textScale * 100).round()}%',
                      ),
                      subtitle: Slider(
                        onChangeStart: (_) => history.begin(draft),
                        onChangeEnd: (_) => setState(() => history.end(draft)),
                        value: draft.textScale,
                        min: 0.85,
                        max: 1.5,
                        divisions: 13,
                        onChanged: (value) => setState(
                          () => draft = draft.copyWith(textScale: value),
                        ),
                      ),
                    ),
                    if (!Platform.isAndroid)
                      ListTile(
                        title: Text('Sidebar width · ${draft.sidebarWidth}px'),
                        subtitle: Slider(
                          onChangeStart: (_) => history.begin(draft),
                          onChangeEnd: (_) =>
                              setState(() => history.end(draft)),
                          value: draft.sidebarWidth.toDouble(),
                          min: 190,
                          max: 330,
                          divisions: 14,
                          onChanged: (value) => setState(
                            () => draft = draft.copyWith(
                              sidebarWidth: value.round(),
                            ),
                          ),
                        ),
                      ),
                    if (!Platform.isAndroid)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: AnchoredSelectField<String>(
                          decoration: const InputDecoration(
                            labelText: 'Opening screen',
                          ),
                          key: ValueKey(draft.openingScreen),
                          initialValue: draft.openingScreen,
                          items: const [
                            DropdownMenuItem(
                              value: 'today',
                              child: Text('Today'),
                            ),
                            DropdownMenuItem(
                              value: 'inbox',
                              child: Text('Inbox'),
                            ),
                            DropdownMenuItem(
                              value: 'calendar',
                              child: Text('Calendar'),
                            ),
                            DropdownMenuItem(
                              value: 'habits',
                              child: Text('Habits'),
                            ),
                            DropdownMenuItem(
                              value: 'goals',
                              child: Text('Goals'),
                            ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setState(
                                () => draft = draft.copyWith(
                                  openingScreen: value,
                                ),
                              );
                            }
                          },
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: AnchoredSelectField<String>(
                        decoration: const InputDecoration(
                          labelText: 'Default calendar view',
                        ),
                        key: ValueKey(draft.calendarDefaultView),
                        initialValue: draft.calendarDefaultView,
                        items: const [
                          DropdownMenuItem(value: 'day', child: Text('Day')),
                          DropdownMenuItem(value: 'week', child: Text('Week')),
                          DropdownMenuItem(
                            value: 'month',
                            child: Text('Month'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setState(
                              () => draft = draft.copyWith(
                                calendarDefaultView: value,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Interface animations'),
                      subtitle: const Text(
                        'Enable subtle transitions and visual effects',
                      ),
                      value: !draft.reducedMotion,
                      onChanged: (value) => setState(
                        () => draft = draft.copyWith(reducedMotion: !value),
                      ),
                    ),
                    if (!Platform.isAndroid)
                      const ListTile(
                        title: Text('Widget appearance'),
                        subtitle: Text(
                          'Configure each widget’s surfaces, opacity and borders in Settings > Widget.',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Material(
              color: dialogBg,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  dialogPadding,
                  AppSpacing.gap,
                  dialogPadding,
                  dialogPadding,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (message != null) ...[
                      Semantics(liveRegion: true, child: Text(message!)),
                      const SizedBox(height: AppSpacing.gap),
                    ],
                    DialogActionBar(
                      children: [
                        TextButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.pop(context),
                          child: const Text('Cancel'),
                        ),
                        FilledButton(
                          onPressed: saving
                              ? null
                              : () async {
                                  setState(() => saving = true);
                                  try {
                                    await ref
                                        .read(appControllerProvider)
                                        .saveCustomization(draft);
                                    if (context.mounted) Navigator.pop(context);
                                  } catch (error) {
                                    if (!mounted) return;
                                    setState(() {
                                      saving = false;
                                      message = 'Could not save theme: $error';
                                    });
                                  }
                                },
                          child: Text(saving ? 'Saving…' : 'Save changes'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
