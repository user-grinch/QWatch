import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'ble_client.dart';
import 'devices.dart';
import 'facekit.dart';
import 'storage.dart';
import 'watch_link.dart';

/// Central app state for BLE, watch face templates, editor, and local SQLite data.
class AppState extends ChangeNotifier {
  final WatchBleClient ble = WatchBleClient();
  final WatchStorage storage = WatchStorage();

  ThemeMode themeMode = ThemeMode.dark;
  Color seedColor = const Color(0xFF6366F1);
  bool useDynamicColor = true;
  bool disclaimerAccepted = false;
  bool autoReconnect = true;
  bool hapticsEnabled = true;
  bool showDevConsole = false;
  String gallerySearch = '';
  String galleryBrandFilter = 'All';
  bool gallerySearchOpen = false;
  int studioSubTab = 0; // 0 = Gallery, 1 = Edit, 2 = My Faces

  List<Map<String, dynamic>> presets = [];
  Map<String, List<Map<String, dynamic>>> templatesByDevice = {};
  List<Map<String, dynamic>> savedFaces = [];
  List<Map<String, dynamic>> healthDays = [];
  List<Map<String, dynamic>> workouts = [];
  Map<String, dynamic> lastWatch = {};

  // Active Face Studio editor state
  Map<String, dynamic>? activeSpec;
  Map<String, dynamic>? originalSpec;
  final List<Map<String, dynamic>> undoStack = [];
  final List<Map<String, dynamic>> redoStack = [];
  ui.Image? customBgImage;

  bool initialized = false;
  bool syncing = false;
  int? activeWorkoutMode;
  DateTime? activeWorkoutStart;

  late final WatchLink _watchLink = WatchLink(onDisconnectRequested: () => ble.disconnect());

  AppState() {
    ble.addListener(notifyListeners);
    ble.addListener(_syncWatchLink);
  }

  void _syncWatchLink() {
    _watchLink.sync(connected: ble.connected, name: lastWatch['name']?.toString() ?? ble.device.name);
  }

  List<Map<String, dynamic>> get currentTemplates {
    final dev = ble.device;
    final cached = templatesByDevice[dev.id];
    if (cached != null) return cached;
    final baseId = dev.isRound ? 'gt2' : 'gs2';
    final baseDev = dev.isRound ? gt2Device : gs2Device;
    final baseList = templatesByDevice[baseId] ?? const [];
    if (baseList.isEmpty || (dev.width == baseDev.width && dev.height == baseDev.height)) {
      return baseList;
    }
    final sx = dev.width / baseDev.width;
    final sy = dev.height / baseDev.height;
    final sf = (sx + sy) / 2;
    final scaled = baseList.map((tpl) {
      final copy = jsonDecode(jsonEncode(tpl)) as Map<String, dynamic>;
      final layers = (copy['layers'] as List?) ?? const [];
      for (final l in layers) {
        if (l is Map<String, dynamic>) {
          if (l['x'] is num) l['x'] = ((l['x'] as num) * sx).round();
          if (l['y'] is num) l['y'] = ((l['y'] as num) * sy).round();
          if (l['w'] is num) l['w'] = ((l['w'] as num) * sx).round();
          if (l['h'] is num) l['h'] = ((l['h'] as num) * sy).round();
          if (l['font_size'] is num) l['font_size'] = ((l['font_size'] as num) * sf).round().clamp(10, 140);
          if (l['stroke_width'] is num) l['stroke_width'] = ((l['stroke_width'] as num) * sf).round().clamp(3, 24);
        }
      }
      return copy;
    }).toList();
    templatesByDevice[dev.id] = scaled;
    return scaled;
  }

  Future<void> init() async {
    if (initialized) return;
    final presetsRaw = await rootBundle.loadString('assets/data/presets.json');
    presets = (jsonDecode(presetsRaw) as List).cast<Map<String, dynamic>>();

    for (final devId in ['gs2', 'gt2']) {
      final raw = await rootBundle.loadString('assets/data/templates_$devId.json');
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      templatesByDevice[devId] = list;
      for (final tpl in list) {
        final bgAsset = (tpl['background'] as Map?)?['asset']?.toString();
        if (bgAsset != null && bgAsset.isNotEmpty) {
          await Facekit.preloadAssetImage(bgAsset);
        }
      }
    }

    final uiPrefs = await storage.getJsonSetting('ui_prefs');
    if (uiPrefs != null) {
      themeMode = switch (uiPrefs['theme']) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };
      final seedHex = uiPrefs['seed_color'] as int?;
      if (seedHex != null) seedColor = Color(seedHex);
      useDynamicColor = uiPrefs['use_dynamic_color'] != false;
      disclaimerAccepted = uiPrefs['disclaimer_accepted'] == true;
      autoReconnect = uiPrefs['auto_reconnect'] != false;
      hapticsEnabled = uiPrefs['haptics'] != false;
      showDevConsole = uiPrefs['show_dev_console'] == true;
    }

    lastWatch = (await storage.getJsonSetting('last_watch')) ?? {};
    await refreshLocalData();

    if (currentTemplates.isNotEmpty) {
      loadTemplateIntoEditor(currentTemplates.first);
    }

    initialized = true;
    notifyListeners();
  }

  Future<void> refreshLocalData() async {
    savedFaces = await storage.listSavedFaces();
    healthDays = await storage.getHealthRange(limit: 60);
    workouts = await storage.listWorkouts(limit: 100);
    notifyListeners();
  }

  Future<void> _saveUiPrefs() async {
    await storage.setJsonSetting('ui_prefs', {
      'theme': switch (themeMode) {
        ThemeMode.light => 'light',
        ThemeMode.system => 'system',
        ThemeMode.dark => 'dark',
      },
      'seed_color': seedColor.toARGB32(),
      'use_dynamic_color': useDynamicColor,
      'disclaimer_accepted': disclaimerAccepted,
      'auto_reconnect': autoReconnect,
      'haptics': hapticsEnabled,
      'show_dev_console': showDevConsole,
    });
  }

  Future<void> setUseDynamicColor(bool value) async {
    useDynamicColor = value;
    await _saveUiPrefs();
    notifyListeners();
  }

  Future<void> setAppPref({bool? autoReconnectVal, bool? hapticsVal, bool? devConsoleVal}) async {
    if (autoReconnectVal != null) autoReconnect = autoReconnectVal;
    if (hapticsVal != null) hapticsEnabled = hapticsVal;
    if (devConsoleVal != null) showDevConsole = devConsoleVal;
    await _saveUiPrefs();
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode) async {
    themeMode = mode;
    await _saveUiPrefs();
    notifyListeners();
  }

  Future<void> setSeedColor(Color color) async {
    seedColor = color;
    await _saveUiPrefs();
    notifyListeners();
  }

  Future<void> toggleTheme() =>
      setTheme(themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light);

  Future<void> acceptDisclaimer() async {
    disclaimerAccepted = true;
    await _saveUiPrefs();
    notifyListeners();
  }

  Future<void> connectWatch(String deviceId, {String? name}) async {
    final info = await ble.connect(deviceId, name: name);
    lastWatch = {
      'device_id': deviceId,
      'name': info['name'] ?? name ?? ble.device.name,
      'profile': ble.device.id,
    };
    await storage.setJsonSetting('last_watch', lastWatch);
    notifyListeners();
  }

  Future<void> syncHealthFromWatch() async {
    if (!ble.connected) return;
    syncing = true;
    notifyListeners();
    try {
      final data = await ble.syncAllHealth();
      await storage.ingestSync(data);
      await refreshLocalData();
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  // ---------------------------------------------------------------------------
  // Face Studio Editor (Undo / Redo / Compare / Compile & Install)
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _clone(Map<String, dynamic> m) =>
      jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

  void loadTemplateIntoEditor(Map<String, dynamic> tpl) {
    activeSpec = _clone(tpl);
    originalSpec = _clone(tpl);
    undoStack.clear();
    redoStack.clear();
    customBgImage = null;
    notifyListeners();
  }

  void setGallerySearch(String value) {
    gallerySearch = value;
    notifyListeners();
  }

  void setGalleryBrandFilter(String value) {
    galleryBrandFilter = value;
    notifyListeners();
  }

  void setGallerySearchOpen(bool open) {
    gallerySearchOpen = open;
    if (open) studioSubTab = 0;
    notifyListeners();
  }

  void setStudioSubTab(int tab) {
    studioSubTab = tab;
    if (tab != 0 && gallerySearchOpen) {
      gallerySearchOpen = false;
    }
    notifyListeners();
  }

  void snapshotUndo() {
    if (activeSpec == null) return;
    undoStack.add(_clone(activeSpec!));
    if (undoStack.length > 40) undoStack.removeAt(0);
    redoStack.clear();
  }

  void updateActiveSpec(void Function(Map<String, dynamic> spec) mutator, {bool recordUndo = true}) {
    if (activeSpec == null) return;
    if (recordUndo) {
      snapshotUndo();
      final next = _clone(activeSpec!);
      mutator(next);
      activeSpec = next;
    } else {
      mutator(activeSpec!);
    }
    notifyListeners();
  }

  void undo() {
    if (undoStack.isEmpty || activeSpec == null) return;
    redoStack.add(_clone(activeSpec!));
    activeSpec = undoStack.removeLast();
    notifyListeners();
  }

  void redo() {
    if (redoStack.isEmpty || activeSpec == null) return;
    undoStack.add(_clone(activeSpec!));
    activeSpec = redoStack.removeLast();
    notifyListeners();
  }

  void resetToOriginal() {
    if (originalSpec == null) return;
    undoStack.add(_clone(activeSpec!));
    activeSpec = _clone(originalSpec!);
    customBgImage = null;
    notifyListeners();
  }

  Future<void> setCustomBackgroundBytes(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    customBgImage = frame.image;
    updateActiveSpec((s) {
      final bg = Map<String, dynamic>.from((s['background'] as Map?) ?? {});
      bg['type'] = 'photo';
      bg['dim'] = bg['dim'] ?? 0.35;
      s['background'] = bg;
    });
  }

  Future<void> saveActiveFace(String name) async {
    if (activeSpec == null) return;
    final id = 'face_${DateTime.now().millisecondsSinceEpoch}';
    await storage.saveFace(
      id: id,
      name: name,
      deviceId: ble.device.id,
      spec: activeSpec!,
    );
    await refreshLocalData();
  }

  Future<Uint8List> compileActiveFace() async {
    if (activeSpec == null) throw StateError('No face loaded');
    return Facekit.compileFace(activeSpec!, ble.device, customBgImage: customBgImage);
  }

  Future<void> installSpecToWatch(Map<String, dynamic> spec, {ui.Image? bgImage}) async {
    final bin = await Facekit.compileFace(spec, ble.device, customBgImage: bgImage);
    await ble.uploadFace(bin);
  }

  /// Fetch real weather for a city via Open-Meteo (free, no API key).
  Future<Map<String, dynamic>> fetchOpenMeteoWeather(String city) async {
    final geoUri = Uri.parse(
      'https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeComponent(city)}&count=1',
    );
    final geoRes = await http.get(geoUri).timeout(const Duration(seconds: 8));
    final geoJson = jsonDecode(geoRes.body) as Map<String, dynamic>;
    final results = (geoJson['results'] as List?) ?? const [];
    if (results.isEmpty) throw StateError('City "$city" not found');
    final loc = results.first as Map<String, dynamic>;
    final lat = loc['latitude'];
    final lon = loc['longitude'];
    final resolvedCity = loc['name']?.toString() ?? city;

    final wxUri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m',
    );
    final wxRes = await http.get(wxUri).timeout(const Duration(seconds: 8));
    final cur = (jsonDecode(wxRes.body) as Map<String, dynamic>)['current'] as Map<String, dynamic>;
    final wmo = (cur['weather_code'] as num?)?.toInt() ?? 0;
    int cond = 1;
    if (wmo == 1 || wmo == 2) {
      cond = 2;
    } else if (wmo == 3) {
      cond = 3;
    } else if (wmo == 45 || wmo == 48) {
      cond = 11;
    } else if (wmo >= 51 && wmo <= 67) {
      cond = 5;
    } else if (wmo >= 71 && wmo <= 77) {
      cond = 9;
    } else if (wmo >= 80 && wmo <= 82) {
      cond = 6;
    } else if (wmo >= 95) {
      cond = 8;
    }

    return {
      'city': resolvedCity,
      'temp_c': ((cur['temperature_2m'] as num?) ?? 24).round(),
      'humidity': ((cur['relative_humidity_2m'] as num?) ?? 55).round(),
      'wind_kmh': ((cur['wind_speed_10m'] as num?) ?? 10).round(),
      'condition': cond,
      'uv': 4,
    };
  }
}
