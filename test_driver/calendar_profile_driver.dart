import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:path/path.dart' as path;

Future<void> main() async {
  final directory = Directory(
    Platform.environment['TODORBIT_REFINEMENT_REPORT'] ??
        (throw StateError('Set TODORBIT_REFINEMENT_REPORT')),
  );
  await directory.create(recursive: true);
  final driver = await FlutterDriver.connect() as VMServiceFlutterDriver;
  final service = driver.serviceClient;
  final isolate = (await service.getVM()).isolates!.firstWhere(
    (item) => item.name == 'main',
  );
  final isolateId = isolate.id!;
  final period = find.byValueKey('calendar-period-label');
  final stats = <String, Object>{};
  const timeout = Duration(seconds: 12);
  Future<void> tap(SerializableFinder target) =>
      driver.tap(target, timeout: timeout);
  Future<void> text(String label) => tap(find.text(label));
  Future<void> capture(String label) async =>
      File(path.join(directory.path, '$label.png'))
          .writeAsBytes(await driver.screenshot());
  Future<void> measure(String name, Future<void> Function() action) async {
    final start = (await service.getVMTimelineMicros()).timestamp!;
    var elapsed = Duration.zero;
    final trace = await driver.traceAction(() async {
      final stopwatch = Stopwatch()..start();
      await action();
      await driver.waitUntilNoTransientCallbacks(timeout: timeout);
      elapsed = stopwatch.elapsed;
    });
    final end = (await service.getVMTimelineMicros()).timestamp!;
    final samples = await service.getCpuSamples(isolateId, start, end - start);
    final summary = TimelineSummary.summarize(trace);
    final metrics = summary.countFrames() > 0 ? summary.summaryJson : null;
    final budgets = <int>[];
    for (final event in trace.events ?? const <TimelineEvent>[]) {
      if (event.name != 'VsyncProcessCallback' || event.phase != 'B') continue;
      final start = int.tryParse('${event.arguments?['StartTime']}');
      final target = int.tryParse('${event.arguments?['TargetTime']}');
      if (start != null && target != null && target > start) {
        budgets.add(target - start);
      }
    }
    budgets.sort();
    final budgetMs = budgets.isEmpty ? null : _quantile(budgets, 0.5) / 1e6;
    stats[name] = {
      'driverElapsedMs': elapsed.inMilliseconds,
      'cpuSamples': samples.sampleCount,
      'frames': summary.countFrames(),
      if (budgetMs != null) 'refreshHz': 1000 / budgetMs,
      'frameBudgetMs': ?budgetMs,
      if (metrics != null) ...{
        'ui': _frameStats(metrics['frame_build_times'] as List<int>, budgetMs),
        'raster': _frameStats(
          metrics['frame_rasterizer_times'] as List<int>,
          budgetMs,
        ),
        'timeline': metrics,
      },
    };
    for (final (label, value) in [
      ('trace', trace.json),
      ('cpu', samples.json),
    ]) {
      await File(path.join(directory.path, '$name-$label.json'))
          .writeAsString(jsonEncode(value));
    }
    stdout.writeln('$name captured');
  }

  try {
    await driver.waitUntilFirstFrameRasterized();
    final fixture = Platform.environment['TDAT_PROFILE_IMPORT'];
    if (fixture != null) {
      final review = find.text('Review and apply');
      SerializableFinder tab(String label) => find.descendant(
        of: find.byType('ChoiceChip'),
        matching: find.text(label),
        firstMatchOnly: true,
      );
      final title =
          (jsonDecode(await File(fixture).readAsString())
                  as Map<String, dynamic>)['title']
              as String;

      final memoryBefore = await service.getMemoryUsage(isolateId);
      await measure('file-to-list', () async {
        final exe = Platform.environment['TODORBIT_REFINEMENT_EXE']!;
        final activation = await Process.start(exe, [
          '--import-file',
          fixture,
        ], workingDirectory: File(exe).parent.path);
        final status = await activation.exitCode.timeout(
          timeout,
          onTimeout: () {
            activation.kill();
            throw TimeoutException('Synthetic import activation did not exit');
          },
        );
        if (status != 0) {
          throw StateError('Synthetic import activation failed: $status');
        }
        await driver.waitFor(review, timeout: timeout);
      });
      final search = find.descendant(
        of: find.byType('ImportListPreview'),
        matching: find.byType('TextField'),
      );
      await measure(
        'list-scroll',
        () => driver.scroll(
          find.descendant(
            of: find.byType('ImportListPreview'),
            matching: find.byType('ListView'),
            firstMatchOnly: true,
          ),
          0,
          -400,
          const Duration(milliseconds: 320),
          timeout: timeout,
        ),
      );
      await measure('list-search', () async {
        await tap(search);
        await driver.enterText(
          'tdat no matching draft title',
          timeout: timeout,
        );
      });
      await driver.enterText('', timeout: timeout);
      await measure('first-calendar', () async {
        await tap(tab('Calendar'));
        await driver.waitFor(
          find.byTooltip('Next calendar period'),
          timeout: timeout,
        );
      });
      await measure(
        'calendar-next',
        () => tap(find.byTooltip('Next calendar period')),
      );
      await measure('repeat-preview', () async {
        for (var i = 0; i < 3; i++) {
          await tap(tab('List'));
          await tap(tab('Calendar'));
        }
      });
      final memoryAfter = await service.getMemoryUsage(isolateId);
      stats['memory'] = {
        'before': memoryBefore.json!,
        'after': memoryAfter.json!,
      };
      await tap(find.byTooltip('Draft actions'));
      await text('Edit import details');
      await tap(
        find.descendant(
          of: find.byType('AlertDialog'),
          matching: find.byType('TextFormField'),
          firstMatchOnly: true,
        ),
      );
      const changedTitle = 'TDAT profile history sample';
      await driver.enterText(changedTitle, timeout: timeout);
      await text('Save to draft');
      await driver.waitFor(find.text(changedTitle), timeout: timeout);
      await measure('undo', () async {
        await tap(find.byTooltip('Undo draft edit'));
        await driver.waitFor(find.text(title), timeout: timeout);
      });
      await measure('redo', () async {
        await tap(find.byTooltip('Redo draft edit'));
        await driver.waitFor(find.text(changedTitle), timeout: timeout);
      });
      await driver.waitFor(
        find.text('Draft · Saved on this device'),
        timeout: timeout,
      );
      await tap(review);
      await capture('review');
      await driver.waitFor(find.text('Apply this import?'), timeout: timeout);
      await measure('apply', () async {
        await text('Apply import');
        await driver.waitFor(find.text('Import applied'), timeout: timeout);
      });
      return;
    }
    await _maximizeTestWindow();
    await driver.waitFor(find.text('All tasks'), timeout: timeout);
    await measure('first-open', () async {
      await text('Calendar');
      await driver.waitFor(period, timeout: timeout);
    });
    await capture('calendar-week-dark');
    await measure('day', () => text('Day'));
    await capture('calendar-day-dark');
    await measure(
      'day-scroll',
      () => driver.scroll(
        find.descendant(
          of: find.byType('CalendarDayView'),
          matching: find.byType('SingleChildScrollView'),
          firstMatchOnly: true,
        ),
        0,
        -530,
        const Duration(milliseconds: 360),
        timeout: timeout,
      ),
    );
    await measure('day-zoom', () => tap(find.byTooltip('Zoom in time slots')));
    await measure('month', () => text('Month'));
    await capture('calendar-month-dark');
    await measure('month-next', () => tap(find.byTooltip('Next period')));
    await measure(
      'month-previous',
      () => tap(find.byTooltip('Previous period')),
    );
    await measure('week', () => text('Week'));
    await text('All tasks');
    await capture('all-tasks-dark');
    final memoryBefore = await service.getMemoryUsage(isolateId);
    await measure('repeated-open', () async {
      for (var i = 0; i < 6; i++) {
        await text('Calendar');
        await driver.waitFor(period, timeout: timeout);
        await text('All tasks');
      }
    });
    final memoryAfter = await service.getMemoryUsage(isolateId);
    stats['memory'] = {
      'before': memoryBefore.json!,
      'after': memoryAfter.json!,
    };
    await text('Upcoming');
    await capture('upcoming-dark');
    await text('Settings');
    await text('Light');
    await tap(find.byTooltip('Close Settings'));
    await capture('upcoming-light');
    await text('All tasks');
    await capture('all-tasks-light');
    await text('Calendar');
    await capture('calendar-week-light');
    await text('Inbox');
    await capture('inbox-light');
    final categories = find.text('Categories (1)');
    try {
      await driver.waitFor(
        find.text('Product studio'),
        timeout: const Duration(milliseconds: 350),
      );
    } on DriverError {
      await tap(categories);
    }
    await text('Product studio');
    await capture('category-light');
    await tap(find.byTooltip('Autumn release'));
    await capture('project-light');
    await tap(find.byTooltip('Today'));
    await capture('today-light');
  } finally {
    await File(path.join(directory.path, 'summary.json'))
        .writeAsString(const JsonEncoder.withIndent('  ').convert(stats));
    await driver.close();
  }
}

double _quantile(List<int> sorted, double fraction) {
  final index = fraction * (sorted.length - 1);
  final low = index.floor();
  return sorted[low] + (index - low) * (sorted[index.ceil()] - sorted[low]);
}

Map<String, Object> _frameStats(List<int> microseconds, double? budgetMs) {
  final sorted = microseconds.toList()..sort();
  if (sorted.isEmpty) return {'samples': 0};
  return {
    'samples': sorted.length,
    'medianMs': _quantile(sorted, 0.5) / 1000,
    'p95Ms': _quantile(sorted, 0.95) / 1000,
    'p99Ms': _quantile(sorted, 0.99) / 1000,
    'worstMs': sorted.last / 1000,
    if (budgetMs != null)
      'overBudgetPercent':
          100 *
          sorted.where((us) => us / 1000 > budgetMs).length /
          sorted.length,
  };
}

Future<void> _maximizeTestWindow() async {
  final executable = Platform.environment['TODORBIT_REFINEMENT_EXE']!;
  final result = await Process.run(
    'powershell.exe',
    [
      '-NoProfile',
      '-Command',
      r'''

Add-Type -MemberDefinition '[DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr hWnd, int command);' -Name Window -Namespace TodorbitProfile
$app = Get-Process -Name Todorbit | Where-Object { $_.Path -eq $env:TODORBIT_REFINEMENT_EXE -and $_.MainWindowHandle -ne 0 }
if (@($app).Count -ne 1) { throw 'Expected one isolated Todorbit window' }
[TodorbitProfile.Window]::ShowWindowAsync($app.MainWindowHandle, 3) | Out-Null
''',
    ],
    environment: {'TODORBIT_REFINEMENT_EXE': executable},
  );
  if (result.exitCode != 0) {
    throw StateError('Could not maximize the isolated test window: $result');
  }
}
