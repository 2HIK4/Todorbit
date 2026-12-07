import 'dart:async';

import 'package:flutter/services.dart';

typedef DesktopFileDropListener = Future<void> Function(MethodCall call);

/// Coordinates the single native `life_manager/file_drop` channel across the
/// global Smart Import host and any mounted task-resource drop zones.
class DesktopFileDropCoordinator {
  DesktopFileDropCoordinator._();

  static final DesktopFileDropCoordinator instance =
      DesktopFileDropCoordinator._();

  static const MethodChannel channel = MethodChannel('life_manager/file_drop');

  final List<DesktopFileDropListener> _listeners = [];
  final Set<Object> _claimedHoverTokens = {};
  bool _installed = false;

  bool get isClaimedByLocalZone => _claimedHoverTokens.isNotEmpty;

  void addListener(DesktopFileDropListener listener) {
    if (!_listeners.contains(listener)) {
      _listeners.add(listener);
    }
    if (!_installed) {
      _installed = true;
      channel.setMethodCallHandler(_dispatch);
    }
  }

  void removeListener(DesktopFileDropListener listener, Object hoverToken) {
    _listeners.remove(listener);
    _claimedHoverTokens.remove(hoverToken);
    if (_listeners.isEmpty && _installed) {
      _installed = false;
      channel.setMethodCallHandler(null);
    }
  }

  void setLocalHoverClaim(Object token, bool claimed) {
    if (claimed) {
      _claimedHoverTokens.add(token);
    } else {
      _claimedHoverTokens.remove(token);
    }
  }

  Future<void> _dispatch(MethodCall call) async {
    if (call.method == 'leave') {
      _claimedHoverTokens.clear();
    }
    for (final listener in List.of(_listeners)) {
      await listener(call);
    }
  }
}
