import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// Mirrors the BLE connection into Android's `WatchLinkService` (a connectedDevice foreground
/// service), so the process — and the link — survive while QWatch is in the background.
///
/// Call [sync] whenever the connection state may have changed; only real transitions reach the
/// platform. The service's "Disconnect" action calls back into [onDisconnectRequested].
class WatchLink {
  WatchLink({
    required this.onDisconnectRequested,
    MethodChannel? channel,
    bool? isAndroid,
    Future<void> Function()? requestNotificationPermission,
  })  : _channel = channel ?? const MethodChannel('com.grinch.qwatch/link'),
        _isAndroid = isAndroid ?? (!kIsWeb && Platform.isAndroid),
        _requestNotificationPermission = requestNotificationPermission ?? _defaultNotificationRequest {
    if (_isAndroid) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'disconnectRequested') await onDisconnectRequested();
        return null;
      });
    }
  }

  final Future<void> Function() onDisconnectRequested;
  final MethodChannel _channel;
  final bool _isAndroid;
  final Future<void> Function() _requestNotificationPermission;
  bool _active = false;
  bool _askedNotifications = false;

  bool get active => _active;

  Future<void> sync({required bool connected, String? name}) async {
    if (!_isAndroid || connected == _active) return;
    _active = connected;
    try {
      if (connected) {
        if (!_askedNotifications) {
          _askedNotifications = true;
          // Without it the service still runs; its notification is just hidden (Android 13+).
          await _requestNotificationPermission();
        }
        await _channel.invokeMethod<bool>('start', {'name': name});
      } else {
        await _channel.invokeMethod<bool>('stop');
      }
    } on PlatformException catch (e) {
      debugPrint('WatchLink ${connected ? 'start' : 'stop'} failed: ${e.code}');
    } on MissingPluginException {
      // Not running on the QWatch Android host (tests, other embedders).
    }
  }

  static Future<void> _defaultNotificationRequest() async {
    try {
      await Permission.notification.request();
    } catch (_) {}
  }
}
