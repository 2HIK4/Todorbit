import 'package:flutter/material.dart';

import '../../domain/models.dart';
import 'app_spacing.dart';

class EventListGroup {
  const EventListGroup(this.key, this.events, {required this.recurring});

  final String key;
  final List<FixedEvent> events;
  final bool recurring;

  bool isPastAt(DateTime now) =>
      events.every((event) => !event.endsAt.isAfter(now));
}

List<EventListGroup> groupListEvents(Iterable<FixedEvent> matchingEvents) {
  final grouped = <String, List<FixedEvent>>{};
  for (final event in matchingEvents) {
    final key = event.repeat == null
        ? 'event:${event.id}'
        : 'series:${event.seriesFamilyId ?? event.id}';
    grouped.putIfAbsent(key, () => []).add(event);
  }
  return [
    for (final entry in grouped.entries)
      EventListGroup(
        entry.key,
        entry.value,
        recurring: entry.value.first.repeat != null,
      ),
  ];
}

class PastEventsHeading extends StatelessWidget {
  const PastEventsHeading({
    super.key,
    required this.expanded,
    required this.onToggle,
  });

  final bool expanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      expanded: expanded,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.related,
        ),
        title: const Text('Past Events'),
        trailing: Icon(expanded ? Icons.expand_less : Icons.expand_more),
        onTap: onToggle,
      ),
    );
  }
}

class EventListGroupView extends StatelessWidget {
  const EventListGroupView({super.key, required this.group, required this.row});

  final EventListGroup group;
  final Widget Function(FixedEvent) row;

  @override
  Widget build(BuildContext context) {
    if (!group.recurring) return row(group.events.single);
    final ordered = List.of(group.events)
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    final now = DateTime.now();
    final past = ordered.where((event) => !event.endsAt.isAfter(now)).toList();
    final next = ordered
        .where((event) => event.endsAt.isAfter(now))
        .firstOrNull;
    final date = next == null
        ? 'Recurring event'
        : MaterialLocalizations.of(context)
              .formatShortDate(next.startsAt.toLocal());
    return ExpansionTile(
      key: PageStorageKey(group.key),
      leading: const Icon(Icons.event_repeat_outlined),
      title: Text((next ?? ordered.first).title),
      subtitle: Text(
        '$date · ${ordered.length} ${ordered.length == 1 ? 'occurrence' : 'occurrences'}',
      ),
      tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.related),
      childrenPadding: const EdgeInsetsDirectional.only(
        start: AppSpacing.related,
      ),
      shape: const Border(),
      collapsedShape: const Border(),
      children: [
        for (final event in ordered)
          if (next == null || event.endsAt.isAfter(now)) row(event),
        if (next != null && past.isNotEmpty)
          ExpansionTile(
            key: PageStorageKey('past:${group.key}'),
            title: const Text('Past occurrences'),
            subtitle: Text('${past.length}'),
            shape: const Border(),
            collapsedShape: const Border(),
            children: [for (final event in past) row(event)],
          ),
      ],
    );
  }
}
