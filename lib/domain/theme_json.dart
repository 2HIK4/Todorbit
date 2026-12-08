enum ThemeModePreference { system, light, dark }

const themePaletteKeys = <String>[
  'background',
  'surface',
  'accent',
  'primaryText',
  'secondaryText',
  'border',
  'info',
  'success',
  'warning',
  'error',
];

const defaultLightInfoHex = '#0E62D0';
const defaultDarkInfoHex = '#56A8FF';

double _hexLuminance(String hex) {
  final argb = int.parse('FF${hex.substring(1)}', radix: 16);
  double channel(int value) {
    final x = value / 255;
    return x <= 0.04045 ? x / 12.92 : _pow((x + 0.055) / 1.055, 2.4);
  }

  return 0.2126 * channel((argb >> 16) & 255) +
      0.7152 * channel((argb >> 8) & 255) +
      0.0722 * channel(argb & 255);
}

double _pow(double base, double exponent) {
  // Exact enough for sRGB gamma 2.4 luminance classification (< 0.25 dark).
  var result = 1.0;
  final whole = exponent.floor();
  for (var i = 0; i < whole; i++) {
    result *= base;
  }
  final frac = exponent - whole;
  return result * (1.0 + frac * (base - 1.0));
}

Map<String, String> normalizeThemePaletteJson(
  Object? source, {
  String? fallbackInfoHex,
}) {
  if (source is! Map<String, dynamic> ||
      source.keys.any((key) => !themePaletteKeys.contains(key))) {
    throw const FormatException(
      'Theme colors must contain the supported tokens',
    );
  }
  final colors = <String, String>{};
  for (final key in themePaletteKeys) {
    if (key == 'info' && !source.containsKey(key)) {
      continue;
    }
    final raw = source[key];
    if (raw is! String || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(raw)) {
      throw FormatException('Invalid $key color');
    }
    colors[key] = raw.toUpperCase();
  }
  if (!colors.containsKey('info')) {
    final inferredFallback =
        fallbackInfoHex ??
        (_hexLuminance(colors['background']!) < 0.25
            ? defaultDarkInfoHex
            : defaultLightInfoHex);
    colors['info'] = inferredFallback.toUpperCase();
  }
  return {for (final key in themePaletteKeys) key: colors[key]!};
}

Map<String, Object> normalizeThemeCustomizationJson(Object? source) {
  if (source is! Map<String, dynamic> || source['version'] != 1) {
    throw const FormatException('Unsupported theme format');
  }
  final presetsRaw = source['presets'];
  if (presetsRaw is! Map<String, dynamic> || presetsRaw.length > 30) {
    throw const FormatException('Invalid theme presets');
  }
  final presets = <String, Map<String, String>>{};
  for (final entry in presetsRaw.entries) {
    if (entry.key.trim().isEmpty || entry.key.length > 60) {
      throw const FormatException('Invalid preset name');
    }
    presets[entry.key] = normalizeThemePaletteJson(entry.value);
  }
  final author = source['author'];
  if (author != null &&
      (author is! String || author.trim().isEmpty || author.length > 100)) {
    throw const FormatException('Invalid theme author');
  }
  final link = source['authorProfile'];
  final profile = link is String ? Uri.tryParse(link) : null;
  if (link != null &&
      (profile == null || profile.scheme != 'https' || profile.host.isEmpty)) {
    throw const FormatException('Invalid theme author profile');
  }
  final compact = source['compact'] ?? false;
  final textScale = source['textScale'] ?? 1;
  final sidebarWidth = source['sidebarWidth'] ?? 238;
  final openingScreen = source['openingScreen'] ?? 'today';
  final calendarDefaultView = source['calendarDefaultView'] ?? 'week';
  final reducedMotion = source['reducedMotion'] ?? false;
  final widgetOpacity = source['widgetOpacity'] ?? 100;
  final detailPresentation = source['detailPresentation'] ?? 'sidePanel';
  if (compact is! bool ||
      textScale is! num ||
      !textScale.isFinite ||
      textScale < 0.85 ||
      textScale > 1.5 ||
      sidebarWidth is! int ||
      sidebarWidth < 190 ||
      sidebarWidth > 330 ||
      openingScreen is! String ||
      !const [
        'today',
        'inbox',
        'calendar',
        'habits',
        'goals',
      ].contains(openingScreen) ||
      calendarDefaultView is! String ||
      !const ['day', 'week', 'month'].contains(calendarDefaultView) ||
      reducedMotion is! bool ||
      widgetOpacity is! int ||
      widgetOpacity < 0 ||
      widgetOpacity > 100 ||
      detailPresentation is! String ||
      !const ['sidePanel', 'fullPage'].contains(detailPresentation)) {
    throw const FormatException('Invalid layout preference');
  }
  return {
    'version': 1,
    'light': normalizeThemePaletteJson(
      source['light'],
      fallbackInfoHex: defaultLightInfoHex,
    ),
    'dark': normalizeThemePaletteJson(
      source['dark'],
      fallbackInfoHex: defaultDarkInfoHex,
    ),
    'presets': presets,
    if (author != null) 'author': author as String,
    if (profile != null) 'authorProfile': profile.toString(),
    'compact': compact,
    'textScale': textScale.toDouble(),
    'sidebarWidth': sidebarWidth,
    'openingScreen': openingScreen,
    'calendarDefaultView': calendarDefaultView,
    'reducedMotion': reducedMotion,
    'widgetOpacity': widgetOpacity,
    'detailPresentation': detailPresentation,
  };
}
