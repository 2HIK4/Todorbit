import 'package:flutter/material.dart';

import '../shared/app_spacing.dart';

class AgendaDateGrid extends StatelessWidget {
  const AgendaDateGrid({
    super.key,
    required this.selected,
    required this.firstWeekday,
    required this.isWeek,
    required this.today,
    required this.counts,
    required this.onSelected,
  });

  final DateTime selected;
  final int firstWeekday;
  final bool isWeek;
  final DateTime today;
  final ({int events, int tasks, int sessions}) Function(DateTime) counts;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final first = isWeek
        ? DateTime(
            selected.year,
            selected.month,
            selected.day - (selected.weekday - firstWeekday + 7) % 7,
          )
        : DateTime(selected.year, selected.month);
    final offset = isWeek ? 0 : (first.weekday - firstWeekday + 7) % 7;
    final cells = isWeek
        ? 7
        : ((offset + DateUtils.getDaysInMonth(first.year, first.month)) / 7)
                  .ceil() *
              7;
    return Column(
      children: [
        Row(
          children: List.generate(
            7,
            (i) => Expanded(
              child: Center(
                child: Text(
                  local.narrowWeekdays[(firstWeekday + i) % 7],
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cells,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisExtent:
                (MediaQuery.textScalerOf(context).scale(25) + AppSpacing.gap)
                    .clamp(AppLayout.minTapTarget, double.infinity),
          ),
          itemBuilder: (context, i) {
            final date = DateTime(
              first.year,
              first.month,
              first.day + i - offset,
            );
            final entries = counts(date);
            final count = entries.events + entries.tasks + entries.sessions;
            final isToday = DateUtils.isSameDay(date, today);
            final isSelected = DateUtils.isSameDay(date, selected);
            return Semantics(
              selected: isSelected,
              label:
                  '${isToday ? 'Today, ' : ''}${local.formatFullDate(date)}, ${entries.events} events, ${entries.tasks} planned tasks, ${entries.sessions} sessions',
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.control),
                onTap: () => onSelected(date),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: isSelected ? scheme.primaryContainer : null,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: isToday
                        ? Border.all(color: scheme.primary, width: 1.5)
                        : null,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${date.day}',
                        maxLines: 1,
                        softWrap: false,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: isToday || isSelected
                              ? FontWeight.bold
                              : null,
                          color: isSelected
                              ? scheme.onPrimaryContainer
                              : date.month != selected.month
                              ? scheme.onSurfaceVariant
                              : null,
                        ),
                      ),
                      const SizedBox(height: 3),
                      if (count > 0)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            count >= 4 ? 1 : count,
                            (_) => Container(
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              width: count >= 4 ? 14 : 4,
                              height: 4,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
