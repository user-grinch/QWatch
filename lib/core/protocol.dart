import 'dart:convert';
import 'dart:typed_data';

/// Complete SMA smable3 protocol implementation for QCY smartwatches.
///
/// Frame format (big-endian):
///   0xAB | flags (u8) | len (u16) | crc16_arc (u16) | cmd (u8) | key (u8) | action (u8) | data...
class SmaProtocol {
  static const String nusService = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';
  static const String nusWrite = '6e400002-b5a3-f393-e0a9-e50e24dcca9e';
  static const String nusNotify = '6e400003-b5a3-f393-e0a9-e50e24dcca9e';

  static const int smaEpochUnix = 946684800; // 2000-01-01 00:00:00 UTC
  static const int faceChunk = 1018;

  // BleKeyFlag actions
  static const int flagUpdate = 0x00;
  static const int flagRead = 0x10;
  static const int flagReadContinue = 0x11;
  static const int flagCreate = 0x20;
  static const int flagDelete = 0x30;
  static const int flagReset = 0x40;

  // (cmd, key) pairs
  static const (int, int) keyTime = (0x02, 0x01);
  static const (int, int) keyTimeZone = (0x02, 0x02);
  static const (int, int) keyPower = (0x02, 0x03);
  static const (int, int) keyFirmwareVersion = (0x02, 0x04);
  static const (int, int) keyBleAddress = (0x02, 0x05);
  static const (int, int) keyUserProfile = (0x02, 0x06);
  static const (int, int) keyStepGoal = (0x02, 0x07);
  static const (int, int) keyBacklight = (0x02, 0x08);
  static const (int, int) keySedentariness = (0x02, 0x09);
  static const (int, int) keyNoDisturbRange = (0x02, 0x0A);
  static const (int, int) keyVibration = (0x02, 0x0B);
  static const (int, int) keyGestureWake = (0x02, 0x0C);
  static const (int, int) keyHrAssistSleep = (0x02, 0x0D);
  static const (int, int) keyHourSystem = (0x02, 0x0E);
  static const (int, int) keyLanguage = (0x02, 0x0F);
  static const (int, int) keyAlarm = (0x02, 0x10);
  static const (int, int) keyHrWarning = (0x02, 0x11);
  static const (int, int) keyHrMonitoring = (0x02, 0x12);
  static const (int, int) keyDrinkWater = (0x02, 0x13);
  static const (int, int) keySleepMonitoring = (0x02, 0x14);
  static const (int, int) keyNotificationSwitch = (0x02, 0x15);
  static const (int, int) keyWatchFaceSwitch = (0x02, 0x17);
  static const (int, int) keyUiPackVersion = (0x02, 0x18);
  static const (int, int) keyLanguagePackVersion = (0x02, 0x19);
  static const (int, int) keyWatchFaceId = (0x02, 0x1B);
  static const (int, int) keySchedule = (0x02, 0x20);
  static const (int, int) keyContacts = (0x02, 0x29);
  static const (int, int) keyQuickReply = (0x02, 0x2A);
  static const (int, int) keyFindWatch = (0x02, 0x34);
  static const (int, int) keyHandWashing = (0x02, 0x35);
  static const (int, int) keyGirlCare = (0x02, 0x36);
  static const (int, int) keyTemperatureUnit = (0x02, 0x37);
  static const (int, int) keyDateFormat = (0x02, 0x38);
  static const (int, int) keyDeviceInfo = (0x02, 0x3E);
  static const (int, int) keySpo2Monitoring = (0x02, 0x41);
  static const (int, int) keyStressMonitoring = (0x02, 0x42);
  static const (int, int) keyWorldClock = (0x02, 0x43);
  static const (int, int) keyStock = (0x02, 0x44);
  static const (int, int) keyAodSettings = (0x02, 0x45);

  static const (int, int) keyIdentity = (0x03, 0x01);
  static const (int, int) keySession = (0x03, 0x02);

  static const (int, int) keyNotification = (0x04, 0x01);
  static const (int, int) keyMusicControl = (0x04, 0x02);
  static const (int, int) keyWeatherRealtime = (0x04, 0x03);
  static const (int, int) keyWeatherForecast = (0x04, 0x04);
  static const (int, int) keyPhoneCallState = (0x04, 0x05);

  static const (int, int) keyActivityRealtime = (0x05, 0x01);
  static const (int, int) keyActivity = (0x05, 0x02);
  static const (int, int) keyHeartRate = (0x05, 0x03);
  static const (int, int) keyBloodPressure = (0x05, 0x04);
  static const (int, int) keySleep = (0x05, 0x05);
  static const (int, int) keyWorkout = (0x05, 0x06);
  static const (int, int) keyLocation = (0x05, 0x07);
  static const (int, int) keyTemperature = (0x05, 0x08);
  static const (int, int) keyBloodOxygen = (0x05, 0x09);
  static const (int, int) keyHrv = (0x05, 0x0A);
  static const (int, int) keyWorkout2 = (0x05, 0x0B);
  static const (int, int) keyPressureStress = (0x05, 0x0C);
  static const (int, int) keyWorkoutRealtime = (0x05, 0x0D);

  static const (int, int) keyCameraControl = (0x06, 0x01);
  static const (int, int) keyFindPhone = (0x06, 0x02);
  static const (int, int) keyReboot = (0x06, 0x03);
  static const (int, int) keyFactoryReset = (0x06, 0x04);
  static const (int, int) keyLiveMeasure = (0x06, 0x05);
  static const (int, int) keyAppSportControl = (0x06, 0x06);

  static const (int, int) keyWatchFace = (0x07, 0x01);
  static const (int, int) keyOtaFirmware = (0x07, 0x02);
  static const (int, int) keyAgpsFile = (0x07, 0x03);

  static final Map<(int, int), String> keyNames = {
    keyTime: 'TIME',
    keyTimeZone: 'TIME_ZONE',
    keyPower: 'POWER',
    keyFirmwareVersion: 'FIRMWARE_VERSION',
    keyBleAddress: 'BLE_ADDRESS',
    keyUserProfile: 'USER_PROFILE',
    keyStepGoal: 'STEP_GOAL',
    keyBacklight: 'BACKLIGHT',
    keySedentariness: 'SEDENTARINESS',
    keyNoDisturbRange: 'NO_DISTURB_RANGE',
    keyVibration: 'VIBRATION',
    keyGestureWake: 'GESTURE_WAKE',
    keyHrAssistSleep: 'HR_ASSIST_SLEEP',
    keyHourSystem: 'HOUR_SYSTEM',
    keyLanguage: 'LANGUAGE',
    keyAlarm: 'ALARM',
    keyHrWarning: 'HR_WARNING',
    keyHrMonitoring: 'HR_MONITORING',
    keyDrinkWater: 'DRINK_WATER',
    keySleepMonitoring: 'SLEEP_MONITORING',
    keyNotificationSwitch: 'NOTIFICATION_SWITCH',
    keyWatchFaceSwitch: 'WATCH_FACE_SWITCH',
    keyUiPackVersion: 'UI_PACK_VERSION',
    keyLanguagePackVersion: 'LANGUAGE_PACK_VERSION',
    keyWatchFaceId: 'WATCH_FACE_ID',
    keySchedule: 'SCHEDULE',
    keyContacts: 'CONTACTS',
    keyQuickReply: 'QUICK_REPLY',
    keyFindWatch: 'FIND_WATCH',
    keyHandWashing: 'HAND_WASHING',
    keyGirlCare: 'GIRL_CARE',
    keyTemperatureUnit: 'TEMPERATURE_UNIT',
    keyDateFormat: 'DATE_FORMAT',
    keyDeviceInfo: 'DEVICE_INFO',
    keySpo2Monitoring: 'SPO2_MONITORING',
    keyStressMonitoring: 'STRESS_MONITORING',
    keyWorldClock: 'WORLD_CLOCK',
    keyStock: 'STOCK',
    keyAodSettings: 'AOD_SETTINGS',
    keyIdentity: 'IDENTITY',
    keySession: 'SESSION',
    keyNotification: 'NOTIFICATION',
    keyMusicControl: 'MUSIC_CONTROL',
    keyWeatherRealtime: 'WEATHER_REALTIME',
    keyWeatherForecast: 'WEATHER_FORECAST',
    keyPhoneCallState: 'PHONE_CALL_STATE',
    keyActivityRealtime: 'ACTIVITY_REALTIME',
    keyActivity: 'ACTIVITY',
    keyHeartRate: 'HEART_RATE',
    keyBloodPressure: 'BLOOD_PRESSURE',
    keySleep: 'SLEEP',
    keyWorkout: 'WORKOUT',
    keyLocation: 'LOCATION',
    keyTemperature: 'TEMPERATURE',
    keyBloodOxygen: 'BLOOD_OXYGEN',
    keyHrv: 'HRV',
    keyWorkout2: 'WORKOUT2',
    keyPressureStress: 'PRESSURE_STRESS',
    keyWorkoutRealtime: 'WORKOUT_REALTIME',
    keyCameraControl: 'CAMERA_CONTROL',
    keyFindPhone: 'FIND_PHONE',
    keyReboot: 'REBOOT',
    keyFactoryReset: 'FACTORY_RESET',
    keyLiveMeasure: 'LIVE_MEASURE',
    keyAppSportControl: 'APP_SPORT_CONTROL',
    keyWatchFace: 'WATCH_FACE',
    keyOtaFirmware: 'OTA_FIRMWARE',
    keyAgpsFile: 'AGPS_FILE',
  };

  static const Map<String, (int, String)> notificationCategories = {
    'generic': (127, 'com.android.mms'),
    'sms': (1, 'com.android.mms'),
    'call': (2, 'com.android.incallui'),
    'wechat': (3, 'com.tencent.mm'),
    'qq': (4, 'com.tencent.mobileqq'),
    'facebook': (5, 'com.facebook.katana'),
    'twitter': (6, 'com.twitter.android'),
    'whatsapp': (7, 'com.whatsapp'),
    'instagram': (8, 'com.instagram.android'),
    'messenger': (9, 'com.facebook.orca'),
    'telegram': (10, 'org.telegram.messenger'),
    'gmail': (11, 'com.google.android.gm'),
    'calendar': (12, 'com.google.android.calendar'),
    'slack': (13, 'com.Slack'),
    'discord': (14, 'com.discord'),
    'line': (15, 'jp.naver.line.android'),
    'skype': (16, 'com.skype.raider'),
    'linkedin': (17, 'com.linkedin.android'),
  };

  static const Map<int, String> weatherConditions = {
    1: 'Sunny',
    2: 'Partly Cloudy',
    3: 'Cloudy',
    4: 'Overcast',
    5: 'Light Rain',
    6: 'Moderate Rain',
    7: 'Heavy Rain',
    8: 'Thunderstorm',
    9: 'Snow',
    10: 'Sleet',
    11: 'Fog',
    12: 'Haze',
    13: 'Windy',
    14: 'Clear Night',
  };

  static const Map<int, String> sleepStages = {
    1: 'deep',
    2: 'light',
    3: 'awake',
    4: 'rem',
    17: 'onset',
    34: 'wakeup',
  };

  static const Map<int, String> languages = {
    0: 'Chinese (Simplified)',
    1: 'English',
    2: 'Spanish',
    3: 'French',
    4: 'German',
    5: 'Italian',
    6: 'Russian',
    7: 'Portuguese',
    8: 'Japanese',
    9: 'Korean',
    10: 'Arabic',
    11: 'Turkish',
    12: 'Polish',
    13: 'Thai',
    14: 'Vietnamese',
    15: 'Indonesian',
    16: 'Hindi',
    17: 'Bengali',
  };

  static const Map<int, String> dateFormats = {
    0: 'YYYY/MM/DD',
    1: 'DD/MM/YYYY',
    2: 'MM/DD/YYYY',
  };

  static const Map<int, Map<String, String>> sportModes = {
    0x07: {'name': 'Indoor Run', 'category': 'Running'},
    0x08: {'name': 'Outdoor Run', 'category': 'Running'},
    0x09: {'name': 'Outdoor Walk', 'category': 'Walking'},
    0x0A: {'name': 'Outdoor Cycling', 'category': 'Cycling'},
    0x0B: {'name': 'Pool Swimming', 'category': 'Water'},
    0x0C: {'name': 'Indoor Cycling', 'category': 'Cycling'},
    0x0D: {'name': 'Free Training', 'category': 'Fitness'},
    0x0E: {'name': 'Trail Run', 'category': 'Running'},
    0x0F: {'name': 'Yoga', 'category': 'Mind & Body'},
    0x10: {'name': 'Half Marathon', 'category': 'Running'},
    0x11: {'name': 'Marathon', 'category': 'Running'},
    0x12: {'name': 'Indoor Walk', 'category': 'Walking'},
    0x13: {'name': 'Race Walking', 'category': 'Walking'},
    0x14: {'name': 'Hiking', 'category': 'Outdoor'},
    0x15: {'name': 'Mountaineering', 'category': 'Outdoor'},
    0x16: {'name': 'Mountain Biking', 'category': 'Cycling'},
    0x17: {'name': 'BMX', 'category': 'Cycling'},
    0x18: {'name': 'Open Water Swim', 'category': 'Water'},
    0x19: {'name': 'Rowing', 'category': 'Water'},
    0x1A: {'name': 'Kayaking', 'category': 'Water'},
    0x1B: {'name': 'Surfing', 'category': 'Water'},
    0x1C: {'name': 'Paddleboarding', 'category': 'Water'},
    0x1D: {'name': 'HIIT', 'category': 'Fitness'},
    0x1E: {'name': 'Strength Training', 'category': 'Fitness'},
    0x1F: {'name': 'Core Training', 'category': 'Fitness'},
    0x20: {'name': 'Elliptical', 'category': 'Cardio'},
    0x21: {'name': 'Rowing Machine', 'category': 'Cardio'},
    0x22: {'name': 'Jump Rope', 'category': 'Cardio'},
    0x23: {'name': 'Stair Climber', 'category': 'Cardio'},
    0x24: {'name': 'Pilates', 'category': 'Mind & Body'},
    0x25: {'name': 'Stretching', 'category': 'Mind & Body'},
    0x26: {'name': 'Aerobics', 'category': 'Cardio'},
    0x27: {'name': 'CrossFit', 'category': 'Fitness'},
    0x28: {'name': 'Functional Training', 'category': 'Fitness'},
    0x29: {'name': 'Kettlebell', 'category': 'Fitness'},
    0x2A: {'name': 'Battle Ropes', 'category': 'Fitness'},
    0x2B: {'name': 'Stepper', 'category': 'Cardio'},
    0x2C: {'name': 'Pull-ups', 'category': 'Fitness'},
    0x2D: {'name': 'Push-ups', 'category': 'Fitness'},
    0x2E: {'name': 'Plank', 'category': 'Fitness'},
    0x30: {'name': 'Football', 'category': 'Ball Sports'},
    0x31: {'name': 'Basketball', 'category': 'Ball Sports'},
    0x32: {'name': 'Badminton', 'category': 'Ball Sports'},
    0x33: {'name': 'Table Tennis', 'category': 'Ball Sports'},
    0x34: {'name': 'Tennis', 'category': 'Ball Sports'},
    0x35: {'name': 'Volleyball', 'category': 'Ball Sports'},
    0x36: {'name': 'Baseball', 'category': 'Ball Sports'},
    0x37: {'name': 'Cricket', 'category': 'Ball Sports'},
    0x38: {'name': 'Rugby', 'category': 'Ball Sports'},
    0x39: {'name': 'Golf', 'category': 'Ball Sports'},
    0x3A: {'name': 'Squash', 'category': 'Ball Sports'},
    0x3B: {'name': 'Pickleball', 'category': 'Ball Sports'},
    0x3C: {'name': 'Hockey', 'category': 'Ball Sports'},
    0x3D: {'name': 'Bowling', 'category': 'Ball Sports'},
    0x40: {'name': 'Boxing', 'category': 'Combat'},
    0x41: {'name': 'Kickboxing', 'category': 'Combat'},
    0x42: {'name': 'Karate', 'category': 'Combat'},
    0x43: {'name': 'Taekwondo', 'category': 'Combat'},
    0x44: {'name': 'Judo', 'category': 'Combat'},
    0x45: {'name': 'Wrestling', 'category': 'Combat'},
    0x46: {'name': 'Muay Thai', 'category': 'Combat'},
    0x47: {'name': 'Fencing', 'category': 'Combat'},
    0x48: {'name': 'Tai Chi', 'category': 'Mind & Body'},
    0x50: {'name': 'Dance', 'category': 'Dance'},
    0x51: {'name': 'Zumba', 'category': 'Dance'},
    0x52: {'name': 'Ballet', 'category': 'Dance'},
    0x53: {'name': 'Street Dance', 'category': 'Dance'},
    0x54: {'name': 'Skiing', 'category': 'Winter'},
    0x55: {'name': 'Snowboarding', 'category': 'Winter'},
    0x56: {'name': 'Ice Skating', 'category': 'Winter'},
    0x57: {'name': 'Rock Climbing', 'category': 'Outdoor'},
    0x58: {'name': 'Skateboarding', 'category': 'Outdoor'},
    0x59: {'name': 'Roller Skating', 'category': 'Outdoor'},
    0x5A: {'name': 'Parkour', 'category': 'Outdoor'},
    0x5B: {'name': 'Orienteering', 'category': 'Outdoor'},
    0x5C: {'name': 'Fishing', 'category': 'Outdoor'},
    0x5D: {'name': 'Archery', 'category': 'Outdoor'},
    0x5E: {'name': 'Horse Riding', 'category': 'Outdoor'},
  };

  // ---------------------------------------------------------------------------
  // Framing & CRC-16/ARC
  // ---------------------------------------------------------------------------

  static int crc16Arc(List<int> data) {
    int crc = 0;
    for (final b in data) {
      crc ^= b & 0xFF;
      for (int i = 0; i < 8; i++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xA001 : (crc >> 1);
      }
    }
    return crc & 0xFFFF;
  }

  static Uint8List buildFrame(
    (int, int) cmdKey,
    int action, [
    List<int> data = const [],
    int flags = 0x01,
  ]) {
    final body = Uint8List(3 + data.length);
    body[0] = cmdKey.$1 & 0xFF;
    body[1] = cmdKey.$2 & 0xFF;
    body[2] = action & 0xFF;
    if (data.isNotEmpty) {
      body.setRange(3, body.length, data);
    }
    final crc = crc16Arc(body);
    final out = Uint8List(6 + body.length);
    final bd = ByteData.sublistView(out);
    bd.setUint8(0, 0xAB);
    bd.setUint8(1, flags & 0xFF);
    bd.setUint16(2, body.length, Endian.big);
    bd.setUint16(4, crc, Endian.big);
    out.setRange(6, out.length, body);
    return out;
  }

  static Map<String, dynamic> parseFrame(Uint8List raw) {
    if (raw.length < 9 || raw[0] != 0xAB) {
      throw const FormatException('Invalid SMA smable3 frame header');
    }
    final bd = ByteData.sublistView(raw);
    final flags = bd.getUint8(1);
    final length = bd.getUint16(2, Endian.big);
    final crc = bd.getUint16(4, Endian.big);
    if (raw.length < 6 + length) {
      throw FormatException('Truncated frame: expected $length bytes, got ${raw.length - 6}');
    }
    final body = raw.sublist(6, 6 + length);
    final expected = crc16Arc(body);
    if (crc != expected) {
      throw FormatException('CRC mismatch: got 0x${crc.toRadixString(16)}, expected 0x${expected.toRadixString(16)}');
    }
    final cmd = body[0];
    final key = body[1];
    final action = body[2];
    final payload = body.sublist(3);
    return {
      'flags': flags,
      'is_reply': (flags & 0x10) != 0,
      'is_nack': (flags & 0x20) != 0,
      'cmd': cmd,
      'key': key,
      'key_name': keyNames[(cmd, key)] ?? 'UNKNOWN_${cmd.toRadixString(16)}_${key.toRadixString(16)}',
      'action': action,
      'payload': payload,
    };
  }

  static int smaTimestamp([DateTime? dt]) {
    final t = (dt ?? DateTime.now()).toUtc();
    final sec = t.millisecondsSinceEpoch ~/ 1000 - smaEpochUnix;
    return sec < 0 ? 0 : sec;
  }

  static DateTime fromSmaTimestamp(int ts) {
    return DateTime.fromMillisecondsSinceEpoch((ts + smaEpochUnix) * 1000, isUtc: true);
  }

  static Uint8List timeBytes(DateTime t) {
    return Uint8List.fromList([
      (t.year - 2000).clamp(0, 255),
      t.month,
      t.day,
      t.hour,
      t.minute,
      t.second,
    ]);
  }

  static Uint8List fixedStr(String text, int size) {
    final encoded = utf8.encode(text);
    final out = Uint8List(size);
    final n = encoded.length < size ? encoded.length : size;
    out.setRange(0, n, encoded);
    return out;
  }

  // ---------------------------------------------------------------------------
  // Encoders
  // ---------------------------------------------------------------------------

  static Uint8List encodeTimeZone(int offsetSeconds) {
    return Uint8List.fromList([(offsetSeconds ~/ 900) & 0xFF]);
  }

  static Uint8List encodeNotification(String title, String body, {String category = 'generic', DateTime? when}) {
    final (catId, pkg) = notificationCategories[category.toLowerCase()] ?? (127, 'com.android.mms');
    var content = utf8.encode(body);
    if (content.length > 250) {
      content = content.sublist(0, 247);
    }
    final t = when ?? DateTime.now();
    final builder = BytesBuilder()
      ..addByte(catId)
      ..add(timeBytes(t))
      ..add(fixedStr(pkg, 32))
      ..add(fixedStr(title, 32))
      ..add(content);
    return builder.toBytes();
  }

  static Uint8List encodeUserProfile({
    int unit = 0,
    int gender = 1,
    int age = 28,
    double heightCm = 175.0,
    double weightKg = 70.0,
  }) {
    final out = Uint8List(7);
    final bd = ByteData.sublistView(out);
    bd.setUint8(0, unit & 1);
    bd.setUint8(1, gender & 1);
    bd.setUint8(2, age.clamp(1, 120));
    bd.setUint16(3, (heightCm * 2).round(), Endian.big);
    bd.setUint16(5, (weightKg * 2).round(), Endian.big);
    return out;
  }

  static Uint8List encodeStepGoal(int steps) {
    final out = Uint8List(4);
    ByteData.sublistView(out).setUint32(0, steps.clamp(1000, 100000), Endian.big);
    return out;
  }

  static Uint8List encodeBacklight({int seconds = 10, int brightness = 80}) {
    return Uint8List.fromList([seconds.clamp(5, 60), brightness.clamp(10, 100)]);
  }

  static Uint8List encodeScheduleReminder({
    required bool enabled,
    int repeatMask = 0x7F,
    int startHour = 9,
    int startMin = 0,
    int endHour = 21,
    int endMin = 0,
    int intervalMin = 60,
  }) {
    return Uint8List.fromList([
      enabled ? 1 : 0,
      repeatMask & 0x7F,
      startHour % 24,
      startMin % 60,
      endHour % 24,
      endMin % 60,
      intervalMin.clamp(5, 240),
    ]);
  }

  static Uint8List encodeTimeRange({
    required bool enabled,
    required int startHour,
    required int startMin,
    required int endHour,
    required int endMin,
  }) {
    return Uint8List.fromList([
      enabled ? 1 : 0,
      startHour % 24,
      startMin % 60,
      endHour % 24,
      endMin % 60,
    ]);
  }

  static Uint8List encodeAlarm({
    required int alarmId,
    required bool enabled,
    required int repeatMask,
    required int hour,
    required int minute,
    String label = '',
  }) {
    final b = BytesBuilder()
      ..add([alarmId & 0xFF, enabled ? 1 : 0, repeatMask & 0x7F, hour % 24, minute % 60])
      ..add(fixedStr(label, 24));
    return b.toBytes();
  }

  static Uint8List encodeWeatherRealtime({
    required int tempC,
    int conditionCode = 1,
    int humidity = 55,
    int windKmh = 12,
    int uvIndex = 4,
    int visibilityKm = 10,
    String city = 'Local',
  }) {
    final hdr = Uint8List(10);
    final bd = ByteData.sublistView(hdr);
    bd.setUint32(0, smaTimestamp(), Endian.big);
    bd.setInt8(4, tempC.clamp(-60, 60));
    bd.setUint8(5, conditionCode & 0xFF);
    bd.setUint8(6, humidity & 0xFF);
    bd.setUint8(7, windKmh & 0xFF);
    bd.setUint8(8, uvIndex & 0xFF);
    bd.setUint8(9, visibilityKm & 0xFF);
    final b = BytesBuilder()
      ..add(hdr)
      ..add(fixedStr(city, 32));
    return b.toBytes();
  }

  static Uint8List encodeAod({
    required bool enabled,
    int style = 0,
    int startHour = 7,
    int startMin = 0,
    int endHour = 22,
    int endMin = 0,
  }) {
    return Uint8List.fromList([
      enabled ? 1 : 0,
      style & 0xFF,
      startHour % 24,
      startMin % 60,
      endHour % 24,
      endMin % 60,
    ]);
  }

  static Uint8List encodeLiveMeasure(String metric, {bool start = true}) {
    const codes = {'hr': 1, 'heart_rate': 1, 'spo2': 2, 'bp': 3, 'stress': 4};
    return Uint8List.fromList([codes[metric.toLowerCase()] ?? 1, start ? 1 : 0]);
  }

  static Uint8List encodeSportControl(int sportMode, int state) {
    return Uint8List.fromList([sportMode & 0xFF, state & 0xFF]);
  }

  static Uint8List encodeContact(int index, String name, String phone) {
    final b = BytesBuilder()
      ..addByte(index & 0xFF)
      ..add(fixedStr(name, 24))
      ..add(fixedStr(phone, 20));
    return b.toBytes();
  }

  static Uint8List encodeWorldClock(int cityId, int offsetMinutes, String cityName) {
    final hdr = Uint8List(2);
    final bd = ByteData.sublistView(hdr);
    bd.setUint8(0, cityId & 0xFF);
    bd.setInt8(1, (offsetMinutes / 15).round().clamp(-48, 56));
    final b = BytesBuilder()
      ..add(hdr)
      ..add(fixedStr(cityName, 32));
    return b.toBytes();
  }

  static Uint8List encodePhoneCall(int state, String caller, [String number = '']) {
    final b = BytesBuilder()
      ..addByte(state & 0xFF)
      ..add(fixedStr(caller, 32))
      ..add(fixedStr(number, 24));
    return b.toBytes();
  }

  static Uint8List encodeHrWarning({required bool enabled, int highBpm = 160, int lowBpm = 45}) {
    final en = enabled ? 1 : 0;
    return Uint8List.fromList([en, en, highBpm.clamp(90, 220), en, lowBpm.clamp(30, 90)]);
  }

  static Uint8List encodeNotificationSwitch(int mask) {
    final out = Uint8List(4);
    ByteData.sublistView(out).setUint32(0, mask & 0xFFFFFFFF, Endian.big);
    return out;
  }

  static Uint8List encodeSchedule({
    required int scheduleId,
    required int year,
    required int month,
    required int day,
    required int hour,
    required int minute,
    int advanceMin = 10,
    String title = '',
    String content = '',
  }) {
    final b = BytesBuilder()
      ..add([
        scheduleId & 0xFF,
        (year - 2000).clamp(0, 255),
        month.clamp(1, 12),
        day.clamp(1, 31),
        hour % 24,
        minute % 60,
        advanceMin.clamp(0, 120),
      ])
      ..add(fixedStr(title, 32))
      ..add(fixedStr(content, 64));
    return b.toBytes();
  }

  static Uint8List encodeQuickReply(int index, String text) {
    final b = BytesBuilder()
      ..addByte(index & 0xFF)
      ..add(fixedStr(text, 64));
    return b.toBytes();
  }

  static Uint8List encodeStock(int stockId, String code, double price, double changePct) {
    final hdr = Uint8List(7);
    final bd = ByteData.sublistView(hdr);
    bd.setUint8(0, stockId & 0xFF);
    bd.setUint32(1, (price * 100).round().clamp(0, 0xFFFFFFFF), Endian.big);
    bd.setInt16(5, (changePct * 100).round().clamp(-32768, 32767), Endian.big);
    final b = BytesBuilder()
      ..add(hdr)
      ..add(fixedStr(code.toUpperCase(), 16));
    return b.toBytes();
  }

  static Uint8List streamPacket(int total, int offset, Uint8List chunk, {int streamType = 0}) {
    final hdr = Uint8List(9);
    final bd = ByteData.sublistView(hdr);
    bd.setUint8(0, streamType & 0xFF);
    bd.setUint32(1, total, Endian.big);
    bd.setUint32(5, offset, Endian.big);
    final b = BytesBuilder()
      ..add(hdr)
      ..add(chunk);
    return b.toBytes();
  }

  // ---------------------------------------------------------------------------
  // Decoders
  // ---------------------------------------------------------------------------

  static Map<String, dynamic> decodeDeviceInfo(Uint8List data) {
    final macLen = data.length < 17 ? data.length : 17;
    final mac = utf8.decode(data.sublist(0, macLen), allowMalformed: true).replaceAll('\x00', '');
    final parts = <String>[];
    if (data.length > 26) {
      int start = 26;
      for (int i = 26; i <= data.length; i++) {
        if (i == data.length || data[i] == 0) {
          if (i > start) {
            parts.add(utf8.decode(data.sublist(start, i), allowMalformed: true));
          }
          start = i + 1;
        }
      }
    }
    return {
      'mac': mac,
      'name': parts.isNotEmpty ? parts[0] : 'QCY Watch',
      'platform': parts.length > 1 ? parts[1] : 'JL',
      'prototype': parts.length > 2 ? parts[2] : 'S5',
      'firmware': parts.length > 3 ? parts[3] : 'unknown',
      'raw_parts': parts,
    };
  }

  static List<Map<String, dynamic>> decodeActivityRecords(Uint8List data) {
    final out = <Map<String, dynamic>>[];
    final bd = ByteData.sublistView(data);
    for (int i = 0; i + 16 <= data.length; i += 16) {
      final ts = bd.getUint32(i, Endian.big);
      final mode = bd.getUint8(i + 4);
      final state = bd.getUint8(i + 5);
      final steps = bd.getUint32(i + 6, Endian.big);
      final calX10 = bd.getUint32(i + 10, Endian.big);
      final distDm = bd.getUint16(i + 14, Endian.big);
      out.add({
        'timestamp': fromSmaTimestamp(ts).toIso8601String(),
        'sma_ts': ts,
        'mode': mode,
        'state': state,
        'steps': steps,
        'calories': (calX10 / 10.0),
        'distance_m': distDm * 10,
      });
    }
    return out;
  }

  static List<Map<String, dynamic>> decodeHeartRateRecords(Uint8List data) {
    final out = <Map<String, dynamic>>[];
    final bd = ByteData.sublistView(data);
    for (int i = 0; i + 6 <= data.length; i += 6) {
      final ts = bd.getUint32(i, Endian.big);
      final bpm = bd.getUint8(i + 4);
      final quality = bd.getUint8(i + 5);
      if (bpm >= 30 && bpm <= 240) {
        out.add({'timestamp': fromSmaTimestamp(ts).toIso8601String(), 'sma_ts': ts, 'bpm': bpm, 'quality': quality});
      }
    }
    return out;
  }

  static List<Map<String, dynamic>> decodeSpo2Records(Uint8List data) {
    final out = <Map<String, dynamic>>[];
    final bd = ByteData.sublistView(data);
    for (int i = 0; i + 6 <= data.length; i += 6) {
      final ts = bd.getUint32(i, Endian.big);
      final val = bd.getUint8(i + 4);
      if (val >= 70 && val <= 100) {
        out.add({'timestamp': fromSmaTimestamp(ts).toIso8601String(), 'sma_ts': ts, 'spo2': val});
      }
    }
    return out;
  }

  static List<Map<String, dynamic>> decodeStressRecords(Uint8List data) {
    final out = <Map<String, dynamic>>[];
    final bd = ByteData.sublistView(data);
    for (int i = 0; i + 6 <= data.length; i += 6) {
      final ts = bd.getUint32(i, Endian.big);
      final stress = bd.getUint8(i + 4);
      final level = bd.getUint8(i + 5);
      if (stress >= 1 && stress <= 100) {
        out.add({'timestamp': fromSmaTimestamp(ts).toIso8601String(), 'sma_ts': ts, 'stress': stress, 'level': level});
      }
    }
    return out;
  }

  static List<Map<String, dynamic>> decodeSleepRecords(Uint8List data) {
    final out = <Map<String, dynamic>>[];
    final bd = ByteData.sublistView(data);
    for (int i = 0; i + 7 <= data.length; i += 7) {
      final ts = bd.getUint32(i, Endian.big);
      final mode = bd.getUint8(i + 4);
      final soft = bd.getUint8(i + 5);
      final strong = bd.getUint8(i + 6);
      out.add({
        'timestamp': fromSmaTimestamp(ts).toIso8601String(),
        'sma_ts': ts,
        'stage_code': mode,
        'stage': sleepStages[mode] ?? 'light',
        'soft_move': soft,
        'strong_move': strong,
      });
    }
    return out;
  }

  static List<Map<String, dynamic>> decodeWorkoutRecords(Uint8List data) {
    final out = <Map<String, dynamic>>[];
    final bd = ByteData.sublistView(data);
    for (int i = 0; i + 48 <= data.length; i += 48) {
      final startTs = bd.getUint32(i, Endian.big);
      final endTs = bd.getUint32(i + 4, Endian.big);
      final durationS = bd.getUint16(i + 8, Endian.big);
      final altitudeM = bd.getUint16(i + 10, Endian.big);
      final spm = bd.getUint8(i + 14);
      final mode = bd.getUint8(i + 15);
      final steps = bd.getUint32(i + 16, Endian.big);
      final distanceM = bd.getUint32(i + 20, Endian.big);
      final caloriesX10 = bd.getUint32(i + 24, Endian.big);
      final speedCmS = bd.getUint16(i + 28, Endian.big);
      final paceSKm = bd.getUint16(i + 30, Endian.big);
      final avgBpm = bd.getUint8(i + 32);
      final maxBpm = bd.getUint8(i + 33);
      final minBpm = bd.getUint8(i + 34);
      final info = sportModes[mode] ?? {'name': 'Sport #$mode', 'category': 'Fitness'};
      out.add({
        'start_time': fromSmaTimestamp(startTs).toIso8601String(),
        'end_time': fromSmaTimestamp(endTs).toIso8601String(),
        'duration_s': durationS,
        'altitude_m': altitudeM,
        'cadence_spm': spm,
        'mode': mode,
        'sport_name': info['name']!,
        'category': info['category']!,
        'steps': steps,
        'distance_m': distanceM,
        'calories': caloriesX10 / 10.0,
        'avg_speed_kmh': (speedCmS * 0.036),
        'avg_pace_s_km': paceSKm,
        'avg_hr': avgBpm,
        'max_hr': maxBpm,
        'min_hr': minBpm,
      });
    }
    return out;
  }

  static (int, int, int) decodeStreamReply(Uint8List data) {
    final bd = ByteData.sublistView(data);
    return (
      bd.getUint8(0),
      bd.getUint32(1, Endian.big),
      bd.getUint32(5, Endian.big),
    );
  }

  static Map<String, dynamic> decodeWatchEvent(int cmd, int key, int action, Uint8List payload) {
    final ck = (cmd, key);
    if (ck == keyFindPhone) {
      final active = payload.isNotEmpty && payload[0] != 0;
      return {'type': 'find_phone', 'label': active ? 'Find Phone Ring' : 'Find Phone Stopped', 'active': active};
    }
    if (ck == keyCameraControl) {
      final code = payload.isNotEmpty ? payload[0] : 2;
      const labels = {0: 'Camera Closed', 1: 'Camera Opened', 2: 'Remote Shutter Pressed'};
      return {'type': 'camera', 'code': code, 'label': labels[code] ?? 'Camera Action $code'};
    }
    if (ck == keyMusicControl) {
      final code = payload.isNotEmpty ? payload[0] : 0;
      const acts = {0: 'pause', 1: 'play', 2: 'next', 3: 'previous', 4: 'vol_up', 5: 'vol_down'};
      final act = acts[code] ?? 'code_$code';
      return {'type': 'music', 'code': code, 'action': act, 'label': 'Watch Media: $act'};
    }
    return {
      'type': 'raw',
      'key_name': keyNames[ck] ?? '0x${cmd.toRadixString(16)}:0x${key.toRadixString(16)}',
      'label': 'Watch Event ${keyNames[ck] ?? ck}',
      'hex': toHex(payload),
    };
  }

  static String toHex(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static Uint8List fromHex(String hex) {
    final clean = hex.replaceAll(RegExp(r'\s+'), '');
    if (clean.length % 2 != 0) throw const FormatException('Odd hex length');
    final out = Uint8List(clean.length ~/ 2);
    for (int i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }
}
