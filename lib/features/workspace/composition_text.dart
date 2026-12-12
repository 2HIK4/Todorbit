import 'package:flutter/material.dart';

import '../../domain/task_view_preferences.dart';
import '../shared/app_motion.dart';
import '../shared/app_spacing.dart';

class CompositionText extends StatefulWidget {
  const CompositionText({
    super.key,
    required this.text,
    required this.display,
    this.style,
    this.checklist = false,
    this.dragHandle,
  });

  final String text;
  final CompositionTextDisplay display;
  final TextStyle? style;
  final bool checklist;
  final Widget? dragHandle;

  @override
  State<CompositionText> createState() => _CompositionTextState();
}

class _CompositionTextState extends State<CompositionText> {
  bool expanded = false;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = widget.display == CompositionTextDisplay.compact;
      final style = widget.style ?? Theme.of(context).textTheme.bodyMedium;
      final handleWidth = widget.dragHandle == null
          ? 0
          : AppLayout.minTapTarget;
      final painter =
          TextPainter(
            text: TextSpan(text: widget.text, style: style),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 2,
            ellipsis: '\u2026',
          )..layout(
            maxWidth: (constraints.maxWidth - handleWidth).clamp(
              0.0,
              double.infinity,
            ),
          );
      final hasMore = compact && painter.didExceedMaxLines;
      painter.dispose();
      final content = SelectionArea(
        child: Text(
          widget.text,
          style: style,
          maxLines: compact && !expanded ? 2 : null,
          overflow: compact && !expanded ? TextOverflow.ellipsis : null,
        ),
      );
      final motion = AppMotion.style(context);
      if (widget.checklist) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.related),
                child: MediaQuery.disableAnimationsOf(context)
                    ? content
                    : AnimatedSize(
                        duration: motion.duration!,
                        curve: motion.curve ?? Curves.linear,
                        alignment: AlignmentDirectional.topStart,
                        child: content,
                      ),
              ),
            ),
            if (hasMore || widget.dragHandle != null)
              SizedBox(
                width: AppLayout.minTapTarget,
                child: Column(
                  children: [
                    ?widget.dragHandle,
                    if (hasMore)
                      IconButton(
                        tooltip: expanded
                            ? 'Collapse checklist item'
                            : 'Expand checklist item',
                        onPressed: () => setState(() => expanded = !expanded),
                        icon: Icon(
                          expanded ? Icons.expand_less : Icons.expand_more,
                          size: AppIconSize.action,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          content,
          if (hasMore)
            TextButton(
              onPressed: () => setState(() => expanded = !expanded),
              child: Text(expanded ? 'Show less' : 'Show more'),
            ),
        ],
      );
    },
  );
}
