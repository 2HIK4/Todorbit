import 'checklist_groups_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_controller.dart';
import '../../data/life_repository.dart';
import '../../domain/models.dart';
import 'composition_text.dart';

export 'checklist_groups_section.dart' show ChecklistItemRow;

class TaskCompositionSection extends ConsumerStatefulWidget {
  const TaskCompositionSection({
    super.key,
    required this.task,
    required this.onAddSubtask,
  });
  final LifeTask task;
  final VoidCallback? onAddSubtask;

  @override
  ConsumerState<TaskCompositionSection> createState() =>
      _TaskCompositionSectionState();
}

class _TaskCompositionSectionState
    extends ConsumerState<TaskCompositionSection> {
  String? error;

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (mounted) setState(() => error = null);
    } catch (failure) {
      if (mounted) setState(() => error = '$failure');
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(appControllerProvider);
    final children = controller.tasks
        .where((task) => controller.taskParents[task.id] == widget.task.id)
        .toList();
    final childDone = children
        .where((task) => task.status == TaskStatus.completed)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChecklistGroupsSection(
          key: ValueKey(widget.task.id),
          taskId: widget.task.id,
        ),
        const SizedBox(height: 12),
        const Divider(),
        Row(
          children: [
            Expanded(
              child: Text(
                'Subtasks${children.isEmpty ? '' : ' · $childDone/${children.length}'}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            if (widget.onAddSubtask != null)
              TextButton.icon(
                onPressed: widget.onAddSubtask,
                icon: const Icon(Icons.add),
                label: const Text('Add subtask'),
              ),
          ],
        ),
        if (controller.taskParents.containsKey(widget.task.id))
          const Text(
            'Subtasks support one level only. Add another step as a checklist item, or add a sibling from the parent task.',
          ),
        for (var index = 0; index < children.length; index++)
          ListTile(
            dense: true,
            leading: IconButton(
              icon: Icon(
                children[index].status == TaskStatus.completed
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: children[index].status == TaskStatus.completed
                    ? Theme.of(context).colorScheme.primary
                    : null,
                size: 20,
              ),
              onPressed: () => _run(
                () => controller.setComplete(
                  children[index],
                  children[index].status != TaskStatus.completed,
                ),
              ),
            ),
            title: CompositionText(
              text: children[index].title,
              display: controller.taskViewPreferences.compositionTextDisplay,
            ),
            subtitle: Text(_statusLabel(children[index].status)),
            trailing: PopupMenuButton<String>(
              tooltip: 'Subtask options',
              icon: const Icon(Icons.more_vert, size: 18),
              onSelected: (action) {
                if (action == 'resources') {
                  _manageSubtaskResources(children[index], controller);
                } else if (action == 'delete') {
                  _run(() => controller.deleteTask(children[index].id));
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'resources', child: Text('Resources')),
                PopupMenuItem(value: 'delete', child: Text('Delete subtask')),
              ],
            ),
            onTap: () => controller.select(children[index].id),
          ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    );
  }

  Future<void> _manageSubtaskResources(
    LifeTask subtask,
    AppController controller,
  ) async {
    final parentId = widget.task.id;
    final parentResources = await controller.repository.taskResources(parentId);
    if (!mounted) return;
    if (parentResources.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No resources attached to the parent task yet.'),
        ),
      );
      return;
    }
    final assigned = (await controller.repository.subtaskResourceIds(
      subtask.id,
    )).toSet();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text('Resources for "${subtask.title}"'),
              content: SizedBox(
                width: 400,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: parentResources.length,
                  itemBuilder: (ctx, i) {
                    final res = parentResources[i];
                    final isChecked = assigned.contains(res.id);
                    return CheckboxListTile(
                      dense: true,
                      title: Text(res.label),
                      subtitle: Text(
                        res.kind.name,
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: isChecked,
                      onChanged: (val) async {
                        if (val == true) {
                          assigned.add(res.id);
                        } else {
                          assigned.remove(res.id);
                        }
                        setDialogState(() {});
                        final currentSubtasks =
                            (await controller.repository.resourceSubtasks(
                              res.id,
                            )).toSet();
                        if (val == true) {
                          currentSubtasks.add(subtask.id);
                        } else {
                          currentSubtasks.remove(subtask.id);
                        }
                        await controller.repository.assignResourceToSubtasks(
                          res.id,
                          currentSubtasks.toList(),
                        );
                      },
                    );
                  },
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

String _statusLabel(TaskStatus status) => switch (status) {
  TaskStatus.notStarted => 'Not started',
  TaskStatus.inProgress => 'In progress',
  TaskStatus.waiting => 'Waiting',
  TaskStatus.onHold => 'On hold',
  TaskStatus.completed => 'Completed',
  TaskStatus.cancelled => 'Cancelled',
};
