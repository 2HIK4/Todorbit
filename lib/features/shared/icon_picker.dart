import 'app_modal_shell.dart';
import 'app_spacing.dart';
import 'dialog_action_bar.dart';

import 'package:flutter/material.dart';

const builtInIcons = <String, IconData>{
  'task': Icons.task_alt_outlined,
  'school': Icons.school_outlined,
  'book': Icons.menu_book_outlined,
  'code': Icons.code,
  'work': Icons.work_outline,
  'home': Icons.home_outlined,
  'fitness': Icons.fitness_center,
  'music': Icons.music_note_outlined,
  'travel': Icons.flight_outlined,
  'shopping': Icons.shopping_bag_outlined,
  'science': Icons.science_outlined,
  'calendar': Icons.calendar_month_outlined,
  'health': Icons.medical_services_outlined,
  'folder': Icons.folder_outlined,
  'star': Icons.star_outline,
  'energy': Icons.bolt_outlined,
  'coffee': Icons.coffee_outlined,
  'heart': Icons.favorite_outline,
  'pets': Icons.pets_outlined,
  'language': Icons.language_outlined,
  'group': Icons.groups_outlined,
  'database': Icons.storage_outlined,
  'draw': Icons.brush_outlined,
  'money': Icons.savings_outlined,
  'time': Icons.schedule_outlined,
  'camera': Icons.camera_alt_outlined,
  'food': Icons.restaurant_outlined,
  'garden': Icons.park_outlined,
  'idea': Icons.lightbulb_outline,
  'build': Icons.build_outlined,
};

const _resetIconValue = '__reset__';

IconData iconForKey(String? key, IconData fallback) =>
    builtInIcons[key] ?? fallback;

Future<(bool, String?)> chooseBuiltInIcon(
  BuildContext context, {
  required String? current,
}) async {
  final result = await showAppModal<String>(
    context: context,
    maxWidth: 420,
    maxHeight: 480,
    minWidth: 300,
    minHeight: 320,
    builder: (_) => _BuiltInIconDialog(current: current),
  );
  if (result == null) return (false, current);
  return (true, result == _resetIconValue ? null : result);
}

class _BuiltInIconDialog extends StatefulWidget {
  const _BuiltInIconDialog({required this.current});

  final String? current;

  @override
  State<_BuiltInIconDialog> createState() => _BuiltInIconDialogState();
}

class _BuiltInIconDialogState extends State<_BuiltInIconDialog> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _close([String? value]) => Navigator.pop(context, value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final needle = _query.trim().toLowerCase();
    final matches = needle.isEmpty
        ? builtInIcons.entries.toList(growable: false)
        : builtInIcons.entries
              .where((entry) => entry.key.contains(needle))
              .toList(growable: false);

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.section,
        AppSpacing.content,
        AppSpacing.small,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text('Choose icon', style: theme.textTheme.titleLarge),
            ),
          ),
          IconButton(
            tooltip: 'Close',
            onPressed: _close,
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
    final search = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.section),
      child: TextField(
        controller: _search,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          labelText: 'Search icons',
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                  icon: const Icon(Icons.close, size: 18),
                ),
        ),
        onChanged: (value) => setState(() => _query = value),
      ),
    );
    final results = matches.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.section),
            child: Semantics(
              liveRegion: true,
              child: Text(
                'No icons match “${_query.trim()}”.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          )
        : Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final entry in matches)
                SizedBox.square(
                  dimension: 52,
                  child: Tooltip(
                    message: entry.key,
                    child: Semantics(
                      selected: widget.current == entry.key,
                      label: '${entry.key} icon',
                      child: IconButton(
                        tooltip: entry.key,
                        style: IconButton.styleFrom(
                          backgroundColor: widget.current == entry.key
                              ? scheme.primaryContainer
                              : scheme.surfaceContainerHigh,
                          foregroundColor: widget.current == entry.key
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        ),
                        onPressed: () => _close(entry.key),
                        icon: Icon(entry.value),
                      ),
                    ),
                  ),
                ),
            ],
          );
    final actions = Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.section,
        0,
        AppSpacing.section,
        AppSpacing.section,
      ),
      child: DialogActionBar(
        children: [
          TextButton(onPressed: _close, child: const Text('Cancel')),
          TextButton(
            onPressed: widget.current == null
                ? null
                : () => _close(_resetIconValue),
            child: const Text('Reset to default'),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        // Keep the controls pinned when they fit with room left for the grid.
        // Very short layouts need to scroll the controls and results together.
        final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final compact = constraints.maxHeight < 280 * textScale;
        if (compact) {
          return Scrollbar(
            controller: _scroll,
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  search,
                  const SizedBox(height: AppSpacing.gap),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.section,
                    ),
                    child: results,
                  ),
                  const SizedBox(height: AppSpacing.gap),
                  actions,
                ],
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            search,
            const SizedBox(height: AppSpacing.gap),
            Expanded(
              child: Scrollbar(
                controller: _scroll,
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.section,
                    0,
                    AppSpacing.section,
                    AppSpacing.related,
                  ),
                  child: results,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.gap),
            actions,
          ],
        );
      },
    );
  }
}
