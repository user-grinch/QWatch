import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wristforge/core/watch_link.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.grinch.qwatch/link.test');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
  });

  WatchLink link({bool android = true, int Function()? onAsk, Future<void> Function()? onDisconnect}) => WatchLink(
        onDisconnectRequested: onDisconnect ?? () async {},
        channel: channel,
        isAndroid: android,
        requestNotificationPermission: () async => onAsk?.call(),
      );

  test('starts once on connect and stops once on disconnect', () async {
    var asked = 0;
    final l = link(onAsk: () => asked++);
    await l.sync(connected: true, name: 'GT2');
    await l.sync(connected: true, name: 'GT2');
    await l.sync(connected: false);
    await l.sync(connected: false);
    expect(calls.map((c) => c.method), ['start', 'stop']);
    expect(calls.first.arguments, {'name': 'GT2'});
    expect(asked, 1);
    expect(l.active, isFalse);
  });

  test('asks for notification permission only on the first connect', () async {
    var asked = 0;
    final l = link(onAsk: () => asked++);
    await l.sync(connected: true);
    await l.sync(connected: false);
    await l.sync(connected: true);
    expect(asked, 1);
  });

  test('does nothing off Android', () async {
    final l = link(android: false);
    await l.sync(connected: true);
    expect(calls, isEmpty);
    expect(l.active, isFalse);
  });

  test('service Disconnect action reaches Dart', () async {
    var disconnected = false;
    link(onDisconnect: () async => disconnected = true);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('disconnectRequested')),
      (_) {},
    );
    expect(disconnected, isTrue);
  });
}
