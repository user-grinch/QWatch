/// BLE protocol family used by a QCY smartwatch.
enum WatchProtocol {
  /// JieLi / SMA smable3 (WatchType.JL = 0xA000) — GS2 (S5), GT2 (S3)
  smable3('SMA smable3 / JieLi', '6e400001-b5a3-f393-e0a9-e50e24dcca9e', '6e400002-b5a3-f393-e0a9-e50e24dcca9e', '6e400003-b5a3-f393-e0a9-e50e24dcca9e'),

  /// UTE BLE protocol (WatchType.UTE = 0x8000) — GTC (S1), GTS (S2), GS (S6), GT S8 (S8), Elite (S11), S15
  ute('UTE BLE', '000055ff-0000-1000-8000-00805f9b34fb', '000033f1-0000-1000-8000-00805f9b34fb', '000033f2-0000-1000-8000-00805f9b34fb'),

  /// UTE Actions BLE protocol (WatchType.UTE_ACTIONS = 0xB000) — Active GT (S7)
  uteActions('UTE Actions', '000056ff-0000-1000-8000-00805f9b34fb', '000034f1-0000-1000-8000-00805f9b34fb', '000034f2-0000-1000-8000-00805f9b34fb'),

  /// EastApex (EA) BLE protocol (WatchType.EA = 0x9000) — GTR (S4), Track S12 (S12)
  ea('EastApex EA', '0000af00-0000-1000-8000-00805f9b34fb', '0000af05-0000-1000-8000-00805f9b34fb', '0000af06-0000-1000-8000-00805f9b34fb'),

  /// RT-Thread PersimWear / QC protocol (WatchType.QC = 0xC000) — Urban GS (S9)
  persimWear('PersimWear QC', '00007033-0000-1000-8000-00805f9b34fb', '00007034-0000-1000-8000-00805f9b34fb', '00007035-0000-1000-8000-00805f9b34fb');

  final String label;
  final String serviceUuid;
  final String txUuid;
  final String rxUuid;

  const WatchProtocol(this.label, this.serviceUuid, this.txUuid, this.rxUuid);
}

/// Device profiles for supported QCY smartwatches.
/// Add new models to [devices] to wire them into BLE discovery,
/// Watch Face Studio scaling, and binary validation.
class DeviceProfile {
  final String id;
  final String name;
  final List<String> blePrefixes;
  final String shape; // 'rect' | 'round'
  final int width;
  final int height;
  final int bgHeight;
  final int cornerRadius;
  final int previewWidth;
  final int previewHeight;
  final String prototype;
  final String chipset;
  final WatchProtocol protocol;
  final List<int> modelIds;
  final int maxFaceBytes;
  final int ioChunkSize;
  final bool supportsAod;
  final bool supportsSpo2;
  final bool supportsStress;
  final bool supportsGpsTrack;
  final bool supportsBtCall;
  final bool supportsCrown;
  final int sportsCount;

  const DeviceProfile({
    required this.id,
    required this.name,
    required this.blePrefixes,
    required this.shape,
    required this.width,
    required this.height,
    int? bgHeight,
    required this.cornerRadius,
    required this.previewWidth,
    required this.previewHeight,
    this.prototype = '',
    this.chipset = 'JieLi / smable3',
    this.protocol = WatchProtocol.smable3,
    this.modelIds = const [],
    this.maxFaceBytes = 327680,
    this.ioChunkSize = 1018,
    this.supportsAod = true,
    this.supportsSpo2 = true,
    this.supportsStress = true,
    this.supportsGpsTrack = true,
    this.supportsBtCall = true,
    this.supportsCrown = true,
    this.sportsCount = 100,
  }) : bgHeight = bgHeight ?? (height + 1);

  bool get isRound => shape == 'round';
}

// -----------------------------------------------------------------------------
// QCY Watch Lineup (S1 - S15)
// -----------------------------------------------------------------------------

const DeviceProfile gs2Device = DeviceProfile(
  id: 'gs2',
  name: 'QCY Watch GS2',
  blePrefixes: ['QCY Watch GS2', 'QCY-GS2', 'GS2'],
  shape: 'rect',
  width: 410,
  height: 502,
  bgHeight: 503,
  cornerRadius: 86,
  previewWidth: 246,
  previewHeight: 302,
  prototype: 'S5',
  chipset: 'JieLi AC7012 / smable3',
  protocol: WatchProtocol.smable3,
  modelIds: [0xAAF2, 0xAAF4],
);

const DeviceProfile gt2Device = DeviceProfile(
  id: 'gt2',
  name: 'QCY Watch GT2',
  blePrefixes: ['QCY Watch GT2', 'QCY-GT2', 'GT2'],
  shape: 'round',
  width: 454,
  height: 454,
  bgHeight: 455,
  cornerRadius: 227,
  previewWidth: 280,
  previewHeight: 280,
  prototype: 'S3',
  chipset: 'JieLi AC7012 / smable3',
  protocol: WatchProtocol.smable3,
  modelIds: [0xAAF1, 0xAAF3, 0xAA84],
);

const DeviceProfile gtcDevice = DeviceProfile(
  id: 'gtc',
  name: 'QCY Watch GTC',
  blePrefixes: ['QCY Watch GTC', 'QCY-GTC', 'GTC'],
  shape: 'rect',
  width: 240,
  height: 280,
  bgHeight: 280,
  cornerRadius: 46,
  previewWidth: 168,
  previewHeight: 196,
  prototype: 'S1',
  chipset: 'UTE / Realtek',
  protocol: WatchProtocol.ute,
  modelIds: [0x8BF1, 0x8BF2, 0x8BF3],
  supportsAod: false,
  supportsBtCall: false,
  supportsCrown: false,
  sportsCount: 70,
);

const DeviceProfile gtsDevice = DeviceProfile(
  id: 'gts',
  name: 'QCY Watch GTS',
  blePrefixes: ['QCY Watch GTS', 'QCY-GTS', 'GTS'],
  shape: 'rect',
  width: 240,
  height: 280,
  bgHeight: 280,
  cornerRadius: 46,
  previewWidth: 168,
  previewHeight: 196,
  prototype: 'S2',
  chipset: 'UTE / Realtek',
  protocol: WatchProtocol.ute,
  modelIds: [0x8AF1, 0x8AF2, 0x8AF3, 0x8AF4],
  supportsAod: false,
  supportsCrown: false,
  sportsCount: 100,
);

const DeviceProfile gtrDevice = DeviceProfile(
  id: 'gtr',
  name: 'QCY Watch GTR',
  blePrefixes: ['QCY Watch GTR', 'QCY-GTR', 'GTR'],
  shape: 'round',
  width: 466,
  height: 466,
  bgHeight: 466,
  cornerRadius: 233,
  previewWidth: 280,
  previewHeight: 280,
  prototype: 'S4',
  chipset: 'EastApex EA',
  protocol: WatchProtocol.ea,
  modelIds: [0x9AF1],
  sportsCount: 100,
);

const DeviceProfile gsDevice = DeviceProfile(
  id: 'gs',
  name: 'QCY Watch GS',
  blePrefixes: ['QCY Watch GS', 'QCY-GS'],
  shape: 'rect',
  width: 320,
  height: 385,
  bgHeight: 385,
  cornerRadius: 56,
  previewWidth: 224,
  previewHeight: 270,
  prototype: 'S6',
  chipset: 'UTE / TFT 2.02"',
  protocol: WatchProtocol.ute,
  modelIds: [0x8AF5, 0x8AF7, 0x8AFB],
  supportsAod: false,
  sportsCount: 100,
);

const DeviceProfile gtDevice = DeviceProfile(
  id: 'gt',
  name: 'QCY Watch GT',
  blePrefixes: ['QCY Watch GT', 'QCY-GT', 'Active GT'],
  shape: 'round',
  width: 466,
  height: 466,
  bgHeight: 466,
  cornerRadius: 233,
  previewWidth: 280,
  previewHeight: 280,
  prototype: 'S7',
  chipset: 'Actions / UTE',
  protocol: WatchProtocol.uteActions,
  modelIds: [0xBAF4],
  sportsCount: 100,
);

const DeviceProfile gtS8Device = DeviceProfile(
  id: 'gt_s8',
  name: 'QCY Watch GT S8',
  blePrefixes: ['QCY Watch GT S8', 'QCY-GT S8', 'GT S8', 'Active GX', 'QCY-S8'],
  shape: 'round',
  width: 466,
  height: 466,
  bgHeight: 466,
  cornerRadius: 233,
  previewWidth: 280,
  previewHeight: 280,
  prototype: 'S8',
  chipset: 'UTE / AMOLED 1.43"',
  protocol: WatchProtocol.ute,
  modelIds: [0x8AF6, 0x8AF8, 0x8AF9, 0x8AFA],
  sportsCount: 110,
);

const DeviceProfile urbanGsDevice = DeviceProfile(
  id: 'urban_gs',
  name: 'QCY Urban GS (S9)',
  blePrefixes: ['QCY Urban GS', 'QCY-S9', 'Urban GS'],
  shape: 'rect',
  width: 410,
  height: 502,
  bgHeight: 502,
  cornerRadius: 86,
  previewWidth: 246,
  previewHeight: 302,
  prototype: 'S9',
  chipset: 'PersimWear / RT-Thread',
  protocol: WatchProtocol.persimWear,
  modelIds: [0xCAF1],
  sportsCount: 110,
);

const DeviceProfile eliteS11Device = DeviceProfile(
  id: 'elite_s11',
  name: 'QCY Watch Elite (S11)',
  blePrefixes: ['QCY Watch Elite', 'QCY Elite', 'QCY-S11', 'Elite'],
  shape: 'round',
  width: 390,
  height: 390,
  bgHeight: 390,
  cornerRadius: 195,
  previewWidth: 240,
  previewHeight: 240,
  prototype: 'S11',
  chipset: 'UTE / AMOLED 1.19"',
  protocol: WatchProtocol.ute,
  modelIds: [0x8CF1, 0x8CF2, 0x8CF3],
  sportsCount: 100,
);

const DeviceProfile trackS12Device = DeviceProfile(
  id: 'track_s12',
  name: 'QCY Track S12',
  blePrefixes: ['QCY Track', 'QCY-S12', 'QCY-S10', 'Track S10', 'Track S12'],
  shape: 'round',
  width: 466,
  height: 466,
  bgHeight: 466,
  cornerRadius: 233,
  previewWidth: 280,
  previewHeight: 280,
  prototype: 'S12',
  chipset: 'EastApex EA / GPS',
  protocol: WatchProtocol.ea,
  modelIds: [0x9AF2],
  sportsCount: 110,
);

const DeviceProfile gts2S15Device = DeviceProfile(
  id: 'gts2_s15',
  name: 'QCY Watch GTS2 (S15)',
  blePrefixes: ['QCY Watch GTS2', 'QCY-GTS2', 'QCY-S15', 'GTS2'],
  shape: 'rect',
  width: 240,
  height: 284,
  bgHeight: 284,
  cornerRadius: 48,
  previewWidth: 168,
  previewHeight: 198,
  prototype: 'S15',
  chipset: 'UTE / HD 1.85"',
  protocol: WatchProtocol.ute,
  modelIds: [0x8BF4],
  supportsAod: false,
  sportsCount: 100,
);

/// Ordered registry (more specific prefixes like GS2/GT2/GTS2/GT S8 come before GS/GT).
final Map<String, DeviceProfile> devices = {
  gs2Device.id: gs2Device,
  gt2Device.id: gt2Device,
  gtS8Device.id: gtS8Device,
  gts2S15Device.id: gts2S15Device,
  urbanGsDevice.id: urbanGsDevice,
  eliteS11Device.id: eliteS11Device,
  trackS12Device.id: trackS12Device,
  gtrDevice.id: gtrDevice,
  gtcDevice.id: gtcDevice,
  gtsDevice.id: gtsDevice,
  gsDevice.id: gsDevice,
  gtDevice.id: gtDevice,
};

DeviceProfile getDevice(String? id) {
  if (id == null) return gs2Device;
  return devices[id.trim().toLowerCase()] ?? gs2Device;
}

DeviceProfile? detectDeviceFromModelId(int modelId) {
  for (final dev in devices.values) {
    if (dev.modelIds.contains(modelId)) return dev;
  }
  return null;
}

bool isKnownWatchName(String? name) {
  if (name == null || name.isEmpty) return false;
  final upper = name.toUpperCase();
  if (upper.contains('QCY')) return true;
  for (final dev in devices.values) {
    for (final p in dev.blePrefixes) {
      if (upper.contains(p.toUpperCase())) return true;
    }
  }
  return false;
}

DeviceProfile detectDeviceFromName(String? name) {
  if (name != null && name.isNotEmpty) {
    final upper = name.toUpperCase();
    for (final dev in devices.values) {
      for (final p in dev.blePrefixes) {
        if (upper.contains(p.toUpperCase())) return dev;
      }
    }
  }
  return gs2Device;
}
