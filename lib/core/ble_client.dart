import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:universal_ble/universal_ble.dart';

import 'devices.dart';
import 'protocol.dart';

class FrameLogEntry {
  final DateTime timestamp;
  final String direction; // 'TX' | 'RX'
  final String keyName;
  final int cmd;
  final int key;
  final int action;
  final String hex;
  final int length;

  FrameLogEntry({
    required this.timestamp,
    required this.direction,
    required this.keyName,
    required this.cmd,
    required this.key,
    required this.action,
    required this.hex,
    required this.length,
  });
}

class ScannedWatch {
  final String deviceId;
  final String name;
  final int rssi;
  final bool isQcy;
  final DeviceProfile profile;
  final bool isConnectedSystem;

  ScannedWatch({
    required this.deviceId,
    required this.name,
    required this.rssi,
    required this.isQcy,
    required this.profile,
    this.isConnectedSystem = false,
  });
}

/// Cross-platform async BLE client for QCY Watch GS2 / GT2 via universal_ble.
class WatchBleClient extends ChangeNotifier {
  DeviceProfile _device = gs2Device;
  String? _deviceId;
  String? _deviceName;
  bool _connected = false;
  bool _connecting = false;
  bool _uploading = false;
  double _uploadProgress = 0.0;
  int _battery = 0;
  Map<String, dynamic> _watchInfo = {};
  String? _lastError;

  int _writeChunkSize = 20;
  String _activeServiceUuid = SmaProtocol.nusService;
  String _activeTxUuid = SmaProtocol.nusWrite;
  bool _preferWithResponse = false;
  final List<int> _rxBuf = [];
  final StreamController<Uint8List> _replyStream = StreamController<Uint8List>.broadcast();
  final Queue<FrameLogEntry> _frameLog = Queue<FrameLogEntry>();
  final Queue<Map<String, dynamic>> _watchEvents = Queue<Map<String, dynamic>>();

  Uint8List _lastRxFrame = Uint8List(0);
  DateTime _lastRxTime = DateTime.fromMillisecondsSinceEpoch(0);
  Future<void> _sendChain = Future.value();
  Future<void> _writeLock = Future.value();

  DeviceProfile get device => _device;
  String? get deviceId => _deviceId;
  String? get deviceName => _deviceName;
  bool get connected => _connected;
  bool get connecting => _connecting;
  bool get uploading => _uploading;
  double get uploadProgress => _uploadProgress;
  int get battery => _battery;
  Map<String, dynamic> get watchInfo => _watchInfo;
  String? get lastError => _lastError;
  List<FrameLogEntry> get frameLog => _frameLog.toList(growable: false);
  List<Map<String, dynamic>> get watchEvents => _watchEvents.toList(growable: false);

  void selectProfile(DeviceProfile profile) {
    _device = profile;
    notifyListeners();
  }

  Future<void> ensurePermissions() async {
    if (!kIsWeb && Platform.isAndroid) {
      await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();
    }
  }

  String _bluezPath(String addr) =>
      '/org/bluez/hci0/dev_${addr.toUpperCase().replaceAll(':', '_')}';

  Future<void> _setBluezLeDiscoveryFilter() async {
    if (kIsWeb || !Platform.isLinux) return;
    try {
      await Process.run('busctl', [
        'call',
        'org.bluez',
        '/org/bluez/hci0',
        'org.bluez.Adapter1',
        'SetDiscoveryFilter',
        'a{sv}',
        '1',
        'Transport',
        's',
        'le',
      ]).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<void> _prepareBluezLe(String addr, {bool forceDisconnectIfStuck = false}) async {
    if (kIsWeb || !Platform.isLinux) return;
    final path = _bluezPath(addr);

    // Try setting PreferredBearer = le. If BlueZ only has BR/EDR cached (no LE bearer yet),
    // run a quick 4-second LE-only scan so BlueZ creates org.bluez.Bearer.LE1.
    var setRes = await Process.run(
      'busctl',
      ['set-property', 'org.bluez', path, 'org.bluez.Device1', 'PreferredBearer', 's', 'le'],
    ).timeout(const Duration(seconds: 6));

    if (setRes.exitCode != 0) {
      try {
        await Process.run('bluetoothctl', ['--timeout', '4', 'scan', 'le'])
            .timeout(const Duration(seconds: 7));
      } catch (_) {}
      try {
        await Process.run(
          'busctl',
          ['set-property', 'org.bluez', path, 'org.bluez.Device1', 'PreferredBearer', 's', 'le'],
        ).timeout(const Duration(seconds: 6));
      } catch (_) {}
    }

    if (forceDisconnectIfStuck) {
      try {
        await Process.run(
          'busctl',
          ['call', 'org.bluez', path, 'org.bluez.Bearer.LE1', 'Disconnect'],
        ).timeout(const Duration(seconds: 8));
        await Future.delayed(const Duration(milliseconds: 600));
      } catch (_) {}
    }

    // Explicitly bring up the LE bearer so BlueZ never binds Classic BR/EDR audio instead of GATT
    try {
      await Process.run(
        'busctl',
        ['call', 'org.bluez', path, 'org.bluez.Bearer.LE1', 'Connect'],
      ).timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  Future<void> _readLinuxKnownWatches(Map<String, ScannedWatch> found) async {
    if (kIsWeb || !Platform.isLinux) return;
    try {
      final res = await Process.run('bluetoothctl', ['devices']).timeout(const Duration(seconds: 4));
      for (final rawLine in res.stdout.toString().split('\n')) {
        final line = rawLine.trim();
        if (!line.startsWith('Device ')) continue;
        final parts = line.split(' ');
        if (parts.length < 2) continue;
        final addr = parts[1].trim().toUpperCase();
        final name = parts.length > 2 ? parts.sublist(2).join(' ').trim() : addr;
        final isQcy = isKnownWatchName(name);
        if (!isQcy && !name.isNotEmpty) continue;
        bool paired = false;
        bool connectedSys = false;
        int rssi = -60;
        if (isQcy) {
          try {
            final info = await Process.run('bluetoothctl', ['info', addr]).timeout(const Duration(seconds: 3));
            final txt = info.stdout.toString();
            for (final il in txt.split('\n')) {
              final s = il.trim();
              if (s.startsWith('Paired:') && s.toLowerCase().contains('yes')) paired = true;
              if ((s.startsWith('Connected:') || s.startsWith('LE.Connected:')) && s.toLowerCase().contains('yes')) {
                connectedSys = true;
              }
              if (s.startsWith('RSSI:')) {
                final m = RegExp(r'\((-?\d+)\)').firstMatch(s);
                if (m != null) rssi = int.tryParse(m.group(1)!) ?? rssi;
              }
            }
          } catch (_) {}
        }
        found[addr] = ScannedWatch(
          deviceId: addr,
          name: name,
          rssi: connectedSys ? -50 : rssi,
          isQcy: isQcy,
          profile: detectDeviceFromName(name),
          isConnectedSystem: paired || connectedSys,
        );
      }
    } catch (_) {}
  }

  Future<List<ScannedWatch>> scan({Duration timeout = const Duration(seconds: 6)}) async {
    await ensurePermissions();
    final found = <String, ScannedWatch>{};

    // 1. Include already-paired/connected Linux BlueZ watches immediately
    await _readLinuxKnownWatches(found);

    // 2. Include already system-connected devices (watches stop advertising while connected)
    try {
      final sys = await UniversalBle.getSystemDevices(
        withServices: WatchProtocol.values.map((p) => p.serviceUuid).toList(),
      );
      for (final d in sys) {
        final name = d.name ?? d.deviceId;
        final isQcy = isKnownWatchName(name);
        found[d.deviceId.toUpperCase()] = ScannedWatch(
          deviceId: d.deviceId.toUpperCase(),
          name: name,
          rssi: -50,
          isQcy: isQcy,
          profile: detectDeviceFromName(name),
          isConnectedSystem: true,
        );
      }
    } catch (_) {}

    UniversalBle.onScanResult = (BleDevice d) {
      final name = d.name ?? '';
      final isQcy = isKnownWatchName(name);
      final key = d.deviceId.toUpperCase();
      if (isQcy || name.isNotEmpty) {
        found[key] = ScannedWatch(
          deviceId: key,
          name: name.isNotEmpty ? name : key,
          rssi: d.rssi ?? found[key]?.rssi ?? -80,
          isQcy: isQcy,
          profile: detectDeviceFromName(name),
          isConnectedSystem: found[key]?.isConnectedSystem ?? false,
        );
      }
    };

    try {
      await _setBluezLeDiscoveryFilter();
      await UniversalBle.startScan();
      await Future.delayed(timeout);
    } finally {
      try {
        await UniversalBle.stopScan();
      } catch (_) {}
      UniversalBle.onScanResult = null;
    }

    final list = found.values.toList();
    list.sort((a, b) {
      if (a.isQcy != b.isQcy) return a.isQcy ? -1 : 1;
      if (a.isConnectedSystem != b.isConnectedSystem) return a.isConnectedSystem ? -1 : 1;
      return b.rssi.compareTo(a.rssi);
    });
    return list;
  }

  Future<Map<String, dynamic>> connect(String targetId, {String? name, int retries = 3}) async {
    if (_connecting) {
      throw StateError('Already connecting to a watch');
    }
    await ensurePermissions();
    _connecting = true;
    _connected = false;
    _lastError = null;
    notifyListeners();

    final normalizedId = targetId.trim().toUpperCase();
    Object? lastErr;

    try {
      // Make sure no background scan is holding the adapter
      try {
        await UniversalBle.stopScan();
      } catch (_) {}

      // Register listener once; ignore transient disconnect events while _connecting is true
      UniversalBle.onConnectionChange = (String id, bool isConn, String? error) {
        if (id.toUpperCase() == _deviceId && !isConn && !_connecting) {
          _connected = false;
          notifyListeners();
        }
      };

      UniversalBle.onValueChange = (String id, String charId, Uint8List value) {
        if (id.toUpperCase() == _deviceId) {
          _onNotify(value);
        }
      };

      for (int attempt = 1; attempt <= retries; attempt++) {
        try {
          _deviceId = normalizedId;
          _deviceName = name ?? normalizedId;
          _device = detectDeviceFromName(_deviceName);
          _rxBuf.clear();
          _lastRxFrame = Uint8List(0);

          // Force LE bearer on Linux before connecting so dual-mode watches don't bind Classic BR/EDR
          await _prepareBluezLe(normalizedId, forceDisconnectIfStuck: attempt > 1);

          await UniversalBle.connect(normalizedId).timeout(const Duration(seconds: 18));
          await Future.delayed(const Duration(milliseconds: 450));

          var services = await UniversalBle.discoverServices(normalizedId).timeout(const Duration(seconds: 15));

          WatchProtocol? matchProtocol() {
            // Check preferred protocol first, then all 5 official QCY protocols
            final order = [
              _device.protocol,
              ...WatchProtocol.values.where((p) => p != _device.protocol),
            ];
            for (final proto in order) {
              final hasSvc = services.any((s) =>
                  s.uuid.toLowerCase() == proto.serviceUuid.toLowerCase() &&
                  s.characteristics.any((c) => c.uuid.toLowerCase() == proto.rxUuid.toLowerCase()));
              if (hasSvc) return proto;
            }
            return null;
          }

          var detectedProto = matchProtocol();
          // BlueZ occasionally exposes GATT services a beat after initial connect
          if (detectedProto == null) {
            await Future.delayed(const Duration(milliseconds: 700));
            services = await UniversalBle.discoverServices(normalizedId).timeout(const Duration(seconds: 15));
            detectedProto = matchProtocol();
          }
          if (detectedProto == null) {
            throw StateError('Watch Bluetooth service not ready yet (GATT characteristic missing)');
          }

          _activeServiceUuid = detectedProto.serviceUuid;
          _activeTxUuid = detectedProto.txUuid;
          _preferWithResponse = false;

          // Avoid requestMtu() on Linux BlueZ where AcquireWrite can race WriteValue
          _writeChunkSize = 20;
          if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
            try {
              final mtu = await UniversalBle.requestMtu(normalizedId, 247).timeout(const Duration(seconds: 5));
              _writeChunkSize = (mtu - 3).clamp(20, 180);
            } catch (_) {
              _writeChunkSize = 20;
            }
          }

          await UniversalBle.setNotifiable(
            normalizedId,
            detectedProto.serviceUuid,
            detectedProto.rxUuid,
            BleInputProperty.notification,
          ).timeout(const Duration(seconds: 8));

          await Future.delayed(const Duration(milliseconds: 300));

          Map<String, dynamic> info = {
            'mac': normalizedId,
            'name': _deviceName ?? _device.name,
            'protocol': detectedProto.label,
          };

          if (detectedProto == WatchProtocol.smable3) {
            // Exact SMA smable3 session login handshake (matches qcywatch/ble.py)
            final loginReply = await send(
              SmaProtocol.keySession,
              SmaProtocol.flagCreate,
              const [0xFF, 0xFF, 0xFF, 0xFF],
              const Duration(seconds: 6),
            );
            if (loginReply.isEmpty || loginReply[0] != 0x00) {
              throw StateError('Watch login rejected (${SmaProtocol.toHex(loginReply)})');
            }
            try {
              final rawInfo = await send(SmaProtocol.keyDeviceInfo, SmaProtocol.flagRead);
              if (rawInfo.isNotEmpty) {
                info = SmaProtocol.decodeDeviceInfo(rawInfo);
                _deviceName = info['name']?.toString() ?? _deviceName;
                _device = detectDeviceFromName(_deviceName);
              }
            } catch (_) {}
          }

          _watchInfo = info;
          _connected = true;
          _connecting = false;
          _lastError = null;
          try {
            if (detectedProto == WatchProtocol.smable3) {
              _battery = await getBattery();
            } else {
              // Standard BLE Battery Service fallback for UTE / EA / PersimWear watches
              final bat = await UniversalBle.readValue(
                normalizedId,
                '0000180f-0000-1000-8000-00805f9b34fb',
                '00002a19-0000-1000-8000-00805f9b34fb',
              ).timeout(const Duration(seconds: 4));
              if (bat.isNotEmpty) _battery = bat[0].clamp(0, 100);
            }
          } catch (_) {}
          notifyListeners();
          return info;
        } catch (e) {
          lastErr = e;
          try {
            await UniversalBle.disconnect(normalizedId);
          } catch (_) {}
          if (attempt < retries) {
            await Future.delayed(const Duration(milliseconds: 1200));
          }
        }
      }

      throw lastErr ?? StateError('Could not connect to watch');
    } catch (e) {
      _connected = false;
      _connecting = false;
      _lastError = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> disconnect() async {
    final id = _deviceId;
    _connected = false;
    _uploading = false;
    notifyListeners();
    if (id != null) {
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
      if (!kIsWeb && Platform.isLinux) {
        try {
          await Process.run(
            'busctl',
            ['call', 'org.bluez', _bluezPath(id), 'org.bluez.Bearer.LE1', 'Disconnect'],
          ).timeout(const Duration(seconds: 6));
        } catch (_) {}
      }
    }
  }

  void _logFrame(String direction, Uint8List raw) {
    try {
      final p = SmaProtocol.parseFrame(raw);
      _frameLog.addLast(FrameLogEntry(
        timestamp: DateTime.now(),
        direction: direction,
        keyName: p['key_name'] as String,
        cmd: p['cmd'] as int,
        key: p['key'] as int,
        action: p['action'] as int,
        hex: SmaProtocol.toHex(raw),
        length: raw.length,
      ));
    } catch (_) {
      _frameLog.addLast(FrameLogEntry(
        timestamp: DateTime.now(),
        direction: direction,
        keyName: 'RAW',
        cmd: 0,
        key: 0,
        action: 0,
        hex: SmaProtocol.toHex(raw),
        length: raw.length,
      ));
    }
    while (_frameLog.length > 200) {
      _frameLog.removeFirst();
    }
  }

  void _onNotify(Uint8List chunk) {
    _rxBuf.addAll(chunk);
    while (_rxBuf.length >= 6) {
      if (_rxBuf[0] != 0xAB) {
        final idx = _rxBuf.indexOf(0xAB);
        if (idx < 0) {
          _rxBuf.clear();
          return;
        }
        _rxBuf.removeRange(0, idx);
        if (_rxBuf.length < 6) return;
      }
      final bodyLen = (_rxBuf[2] << 8) | _rxBuf[3];
      final totalLen = 6 + bodyLen;
      if (_rxBuf.length < totalLen) return;

      final frame = Uint8List.fromList(_rxBuf.sublist(0, totalLen));
      _rxBuf.removeRange(0, totalLen);

      // Deduplicate identical RX bursts within 120ms (prevents offset 1018 loop)
      final now = DateTime.now();
      if (_bytesEqual(frame, _lastRxFrame) && now.difference(_lastRxTime).inMilliseconds < 120) {
        continue;
      }
      _lastRxFrame = frame;
      _lastRxTime = now;

      _logFrame('RX', frame);

      try {
        final parsed = SmaProtocol.parseFrame(frame);
        final isReply = parsed['is_reply'] as bool;
        if (!isReply) {
          final evt = SmaProtocol.decodeWatchEvent(
            parsed['cmd'] as int,
            parsed['key'] as int,
            parsed['action'] as int,
            parsed['payload'] as Uint8List,
          );
          _watchEvents.addLast({...evt, 'ts': now.toIso8601String()});
          while (_watchEvents.length > 80) {
            _watchEvents.removeFirst();
          }
          // ACK unsolicited watch event (avoid colliding during watch face upload)
          if (!_uploading) {
            final ack = SmaProtocol.buildFrame(
              (parsed['cmd'] as int, parsed['key'] as int),
              parsed['action'] as int,
              const [0x00],
              0x11,
            );
            _writeRaw(ack).catchError((_) {});
          }
          notifyListeners();
          continue;
        }
      } catch (_) {}

      _replyStream.add(frame);
    }
  }

  bool _bytesEqual(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _writeRaw(Uint8List frame) {
    final completer = Completer<void>();
    _writeLock = _writeLock.then((_) async {
      try {
        final id = _deviceId;
        if (id == null) throw StateError('Watch not connected');
        _logFrame('TX', frame);
        final paceMs = (!kIsWeb && Platform.isAndroid) ? 16 : 8;

        for (int off = 0; off < frame.length; off += _writeChunkSize) {
          final end = (off + _writeChunkSize < frame.length) ? off + _writeChunkSize : frame.length;
          final part = frame.sublist(off, end);

          Object? lastErr;
          bool wrote = false;
          for (int attempt = 0; attempt < 5; attempt++) {
            final mode = _preferWithResponse ? BleOutputProperty.withResponse : BleOutputProperty.withoutResponse;
            try {
              await UniversalBle.writeValue(
                id,
                _activeServiceUuid,
                _activeTxUuid,
                part,
                mode,
              ).timeout(const Duration(seconds: 6));
              wrote = true;
              break;
            } catch (e) {
              lastErr = e;
              // If withoutResponse fails twice on Android, switch to withResponse or shrink chunk
              if (attempt == 1 && !_preferWithResponse) {
                _preferWithResponse = true;
              }
              await Future.delayed(Duration(milliseconds: 35 * (attempt + 1)));
            }
          }
          if (!wrote) {
            throw lastErr ?? StateError('Failed to write BLE packet');
          }
          if (end < frame.length) {
            await Future.delayed(Duration(milliseconds: paceMs));
          }
        }
        completer.complete();
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<Uint8List> send(
    (int, int) cmdKey,
    int action, [
    List<int> data = const [],
    Duration timeout = const Duration(seconds: 6),
  ]) {
    final completer = Completer<Uint8List>();
    _sendChain = _sendChain.then((_) async {
      try {
        final frame = SmaProtocol.buildFrame(cmdKey, action, data);
        final futureReply = _replyStream.stream.firstWhere((raw) {
          try {
            final p = SmaProtocol.parseFrame(raw);
            return p['cmd'] == cmdKey.$1 && p['key'] == cmdKey.$2;
          } catch (_) {
            return false;
          }
        }).timeout(timeout);
        await _writeRaw(frame);
        final reply = await futureReply;
        final parsed = SmaProtocol.parseFrame(reply);
        if (parsed['is_nack'] == true) {
          throw StateError('Watch returned NACK for ${parsed['key_name']}');
        }
        completer.complete(parsed['payload'] as Uint8List);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  Future<Uint8List> readPaged((int, int) cmdKey) async {
    final buf = BytesBuilder();
    var payload = await send(cmdKey, SmaProtocol.flagRead);
    while (payload.isNotEmpty) {
      buf.add(payload);
      if (payload.length < 16) break;
      try {
        payload = await send(cmdKey, SmaProtocol.flagReadContinue, const [], const Duration(seconds: 3));
      } catch (_) {
        break;
      }
    }
    return buf.toBytes();
  }

  // ---------------------------------------------------------------------------
  // High-level Watch Operations
  // ---------------------------------------------------------------------------

  Future<int> getBattery() async {
    final raw = await send(SmaProtocol.keyPower, SmaProtocol.flagRead);
    final pct = raw.isNotEmpty ? raw[0] : 0;
    _battery = pct;
    notifyListeners();
    return pct;
  }

  Future<void> syncTime() async {
    final now = DateTime.now();
    await send(SmaProtocol.keyTimeZone, SmaProtocol.flagUpdate, SmaProtocol.encodeTimeZone(now.timeZoneOffset.inSeconds));
    await send(SmaProtocol.keyTime, SmaProtocol.flagUpdate, SmaProtocol.timeBytes(now));
  }

  Future<void> findWatch() async {
    await send(SmaProtocol.keyFindWatch, SmaProtocol.flagUpdate, const [0x01]);
  }

  Future<void> sendNotification(String title, String body, {String category = 'generic'}) async {
    await send(SmaProtocol.keyNotification, SmaProtocol.flagUpdate, SmaProtocol.encodeNotification(title, body, category: category));
  }

  Future<void> pushWeather({
    required int tempC,
    int condition = 1,
    int humidity = 55,
    int windKmh = 12,
    int uv = 4,
    String city = 'Local',
  }) async {
    await send(
      SmaProtocol.keyWeatherRealtime,
      SmaProtocol.flagUpdate,
      SmaProtocol.encodeWeatherRealtime(
        tempC: tempC,
        conditionCode: condition,
        humidity: humidity,
        windKmh: windKmh,
        uvIndex: uv,
        city: city,
      ),
    );
  }

  Future<void> setStepGoal(int steps) async {
    await send(SmaProtocol.keyStepGoal, SmaProtocol.flagUpdate, SmaProtocol.encodeStepGoal(steps));
  }

  Future<void> setBacklight({required int seconds, required int brightness}) async {
    await send(SmaProtocol.keyBacklight, SmaProtocol.flagUpdate, SmaProtocol.encodeBacklight(seconds: seconds, brightness: brightness));
  }

  Future<void> setHourSystem(bool hour24) async {
    await send(SmaProtocol.keyHourSystem, SmaProtocol.flagUpdate, [hour24 ? 0 : 1]);
  }

  Future<void> setTempUnit(bool celsius) async {
    await send(SmaProtocol.keyTemperatureUnit, SmaProtocol.flagUpdate, [celsius ? 0 : 1]);
  }

  Future<void> setVibration(int level) async {
    await send(SmaProtocol.keyVibration, SmaProtocol.flagUpdate, [level.clamp(0, 5)]);
  }

  Future<void> setAod({required bool enabled, int style = 0, int startH = 7, int endH = 22}) async {
    await send(SmaProtocol.keyAodSettings, SmaProtocol.flagUpdate, SmaProtocol.encodeAod(enabled: enabled, style: style, startHour: startH, endHour: endH));
  }

  Future<void> setGestureWake({required bool enabled, int startH = 7, int endH = 22}) async {
    await send(SmaProtocol.keyGestureWake, SmaProtocol.flagUpdate, SmaProtocol.encodeTimeRange(enabled: enabled, startHour: startH, startMin: 0, endHour: endH, endMin: 30));
  }

  Future<void> setDnd({required bool enabled, int startH = 23, int endH = 7}) async {
    await send(SmaProtocol.keyNoDisturbRange, SmaProtocol.flagUpdate, SmaProtocol.encodeTimeRange(enabled: enabled, startHour: startH, startMin: 0, endHour: endH, endMin: 0));
  }

  Future<void> setAlarm({
    required int id,
    required bool enabled,
    required int repeatMask,
    required int hour,
    required int minute,
    String label = '',
  }) async {
    await send(SmaProtocol.keyAlarm, SmaProtocol.flagUpdate, SmaProtocol.encodeAlarm(alarmId: id, enabled: enabled, repeatMask: repeatMask, hour: hour, minute: minute, label: label));
  }

  Future<void> triggerLiveMeasure(String metric, {bool start = true}) async {
    await send(SmaProtocol.keyLiveMeasure, SmaProtocol.flagUpdate, SmaProtocol.encodeLiveMeasure(metric, start: start));
  }

  Future<void> controlWorkout(int sportMode, int state) async {
    await send(SmaProtocol.keyAppSportControl, SmaProtocol.flagUpdate, SmaProtocol.encodeSportControl(sportMode, state));
  }

  Future<void> switchWatchFace(int index) async {
    await send(SmaProtocol.keyWatchFaceSwitch, SmaProtocol.flagUpdate, [index.clamp(0, 255)]);
  }

  Future<void> rebootWatch() async {
    await send(SmaProtocol.keyReboot, SmaProtocol.flagUpdate, const [0x01]);
  }

  Future<Map<String, dynamic>> syncAllHealth() async {
    Future<Uint8List> safeRead((int, int) k) async {
      try {
        return await send(k, SmaProtocol.flagRead);
      } catch (_) {
        return Uint8List(0);
      }
    }

    Future<Uint8List> safePaged((int, int) k) async {
      try {
        return await readPaged(k);
      } catch (_) {
        return Uint8List(0);
      }
    }

    final rt = SmaProtocol.decodeActivityRecords(await safeRead(SmaProtocol.keyActivityRealtime));
    final activity = SmaProtocol.decodeActivityRecords(await safePaged(SmaProtocol.keyActivity));
    final hr = SmaProtocol.decodeHeartRateRecords(await safePaged(SmaProtocol.keyHeartRate));
    final spo2 = SmaProtocol.decodeSpo2Records(await safePaged(SmaProtocol.keyBloodOxygen));
    final stress = SmaProtocol.decodeStressRecords(await safePaged(SmaProtocol.keyPressureStress));
    final sleep = SmaProtocol.decodeSleepRecords(await safePaged(SmaProtocol.keySleep));
    final workouts = SmaProtocol.decodeWorkoutRecords(await safePaged(SmaProtocol.keyWorkout2));

    return {
      'realtime': rt.isNotEmpty ? rt.first : {'steps': 0, 'calories': 0.0, 'distance_m': 0},
      'activity': activity,
      'heart_rate': hr,
      'spo2': spo2,
      'stress': stress,
      'sleep': sleep,
      'workouts': workouts,
      'synced_at': DateTime.now().toIso8601String(),
    };
  }

  Future<void> uploadFace(
    Uint8List data, {
    void Function(int sent, int total)? onProgress,
  }) async {
    if (!_connected) throw StateError('Connect to a watch before uploading a face');
    _uploading = true;
    _uploadProgress = 0.0;
    notifyListeners();

    final total = data.length;
    final chunkSize = _device.ioChunkSize;
    int offset = 0;

    try {
      while (offset < total) {
        final end = (offset + chunkSize < total) ? offset + chunkSize : total;
        final pkt = SmaProtocol.streamPacket(total, offset, data.sublist(offset, end));
        final reply = await send(SmaProtocol.keyWatchFace, SmaProtocol.flagUpdate, pkt, const Duration(seconds: 12));
        if (reply.length >= 9) {
          final (status, _, nextOff) = SmaProtocol.decodeStreamReply(reply);
          if (status != 0 && status != 1) {
            throw StateError('Watch rejected face stream at offset $offset (status=$status)');
          }
          if (nextOff > offset) {
            offset = nextOff;
          } else {
            offset = end;
          }
        } else {
          offset = end;
        }
        _uploadProgress = (offset / total).clamp(0.0, 1.0);
        onProgress?.call(offset, total);
        notifyListeners();
      }
    } finally {
      _uploading = false;
      notifyListeners();
    }
  }
}
