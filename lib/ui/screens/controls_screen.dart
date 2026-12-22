import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_state.dart';
import '../../core/devices.dart';
import '../../core/protocol.dart';
import '../theme.dart';
import '../widgets/chrono_logo.dart';
import '../widgets/expressive.dart';

/// Settings and watch controls screen (2-column layout on wider screens).
class ControlsScreen extends StatefulWidget {
  final AppState state;

  const ControlsScreen({super.key, required this.state});

  @override
  State<ControlsScreen> createState() => _ControlsScreenState();
}

class _ControlsScreenState extends State<ControlsScreen> {
  final _notifTitle = TextEditingController(text: 'QWatch');
  final _notifBody = TextEditingController(text: 'Hello from QWatch!');
  String _notifCat = 'whatsapp';

  final _cityCtrl = TextEditingController(text: 'Dhaka');
  int _tempC = 24;
  int _humidity = 60;
  int _wind = 12;
  int _wxCond = 1;

  bool _hour24 = true;
  bool _celsius = true;
  bool _aodEnabled = true;
  bool _gestureWake = true;
  bool _dndEnabled = false;
  double _brightness = 85;
  final double _backlightSec = 10;
  double _vibration = 3;

  final _cmdCtrl = TextEditingController(text: '02');
  final _keyCtrl = TextEditingController(text: '03');
  final _actCtrl = TextEditingController(text: '10');
  final _hexCtrl = TextEditingController();
  String _rawReply = '';

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _runWatch(Future<void> Function() fn, String okMsg) async {
    if (!widget.state.ble.connected) {
      _snack('Connect your QCY watch first.', error: true);
      return;
    }
    try {
      await fn();
      _snack(okMsg);
    } catch (e) {
      _snack('Failed: $e', error: true);
    }
  }

  Future<void> _fetchWeather() async {
    try {
      final wx = await widget.state.fetchOpenMeteoWeather(_cityCtrl.text.trim());
      setState(() {
        _cityCtrl.text = wx['city'].toString();
        _tempC = (wx['temp_c'] as num).toInt();
        _humidity = (wx['humidity'] as num).toInt();
        _wind = (wx['wind_kmh'] as num).toInt();
        _wxCond = (wx['condition'] as num).toInt();
      });
      _snack('Fetched live weather for ${_cityCtrl.text}: $_tempC°C');
    } catch (e) {
      _snack('Weather lookup failed: $e', error: true);
    }
  }

  Future<void> _sendRawFrame() async {
    if (!widget.state.ble.connected) {
      _snack('Connect your watch first.', error: true);
      return;
    }
    try {
      final cmd = int.parse(_cmdCtrl.text.trim(), radix: 16);
      final key = int.parse(_keyCtrl.text.trim(), radix: 16);
      final act = int.parse(_actCtrl.text.trim(), radix: 16);
      final data = _hexCtrl.text.trim().isEmpty ? <int>[] : SmaProtocol.fromHex(_hexCtrl.text);
      final reply = await widget.state.ble.send((cmd, key), act, data);
      setState(() => _rawReply = 'RX (${reply.length}B): ${SmaProtocol.toHex(reply)}');
    } catch (e) {
      setState(() => _rawReply = 'Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: LayoutBuilder(
            builder: (context, c) {
              final leftCol = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildWatchDisplaySection(context),
                  const SizedBox(height: 20),
                  _buildQuickActionsSection(context),
                  const SizedBox(height: 20),
                  _buildWeatherAndAlertsSection(context),
                ],
              );

              final rightCol = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildAppCustomizationSection(context),
                  if (widget.state.showDevConsole) ...[
                    const SizedBox(height: 16),
                    _buildDevConsoleCard(context),
                  ],
                  const SizedBox(height: 20),
                  _buildEcosystemSection(context),
                  const SizedBox(height: 20),
                  _buildAboutSection(context),
                ],
              );

              if (c.maxWidth >= 900) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: leftCol),
                    const SizedBox(width: 22),
                    Expanded(flex: 9, child: rightCol),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  leftCol,
                  const SizedBox(height: 20),
                  rightCol,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildWatchDisplaySection(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(title: 'Watch Display & Behavior', subtitle: 'Synced directly to your QCY watch'),
        ExpressiveGroupedList(
          children: [
            ExpressiveSettingTile(
              icon: Icons.schedule_rounded,
              title: '24-Hour Time Format',
              subtitle: 'Switch between 24h and 12h AM/PM',
              trailing: Switch(
                value: _hour24,
                onChanged: (v) {
                  setState(() => _hour24 = v);
                  _runWatch(() => widget.state.ble.setHourSystem(v), 'Updated clock format');
                },
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.thermostat_rounded,
              title: 'Celsius (°C)',
              subtitle: 'Temperature unit on your watch',
              trailing: Switch(
                value: _celsius,
                onChanged: (v) {
                  setState(() => _celsius = v);
                  _runWatch(() => widget.state.ble.setTempUnit(v), 'Updated temperature unit');
                },
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.brightness_auto_rounded,
              title: 'Always-On Display (AOD)',
              subtitle: 'Active 07:00 – 22:00',
              trailing: Switch(
                value: _aodEnabled,
                onChanged: (v) {
                  setState(() => _aodEnabled = v);
                  _runWatch(() => widget.state.ble.setAod(enabled: v), 'Updated AOD');
                },
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.back_hand_rounded,
              title: 'Raise-to-Wake',
              subtitle: 'Wake screen when lifting your wrist',
              trailing: Switch(
                value: _gestureWake,
                onChanged: (v) {
                  setState(() => _gestureWake = v);
                  _runWatch(() => widget.state.ble.setGestureWake(enabled: v), 'Updated raise-to-wake');
                },
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.do_not_disturb_on_rounded,
              title: 'Do Not Disturb',
              subtitle: 'Silence alerts from 23:00 to 07:00',
              trailing: Switch(
                value: _dndEnabled,
                onChanged: (v) {
                  setState(() => _dndEnabled = v);
                  _runWatch(() => widget.state.ble.setDnd(enabled: v), 'Updated DND');
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Display Brightness', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      Text('${_brightness.round()}%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: cs.primary)),
                    ],
                  ),
                  Slider(
                    value: _brightness,
                    min: 10,
                    max: 100,
                    label: '${_brightness.round()}%',
                    onChanged: (v) => setState(() => _brightness = v),
                    onChangeEnd: (_) => _runWatch(
                      () => widget.state.ble.setBacklight(seconds: _backlightSec.round(), brightness: _brightness.round()),
                      'Updated display brightness',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Vibration Intensity', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                      Text('${_vibration.round()} / 5', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: cs.primary)),
                    ],
                  ),
                  Slider(
                    value: _vibration,
                    min: 0,
                    max: 5,
                    divisions: 5,
                    label: '${_vibration.round()} / 5',
                    onChanged: (v) => setState(() => _vibration = v),
                    onChangeEnd: (v) => _runWatch(() => widget.state.ble.setVibration(v.round()), 'Updated vibration'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickActionsSection(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(title: 'Quick Watch Actions', subtitle: 'Instant commands for your watch'),
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 64,
          ),
          children: [
            _actionTile(Icons.access_time_rounded, cs.primary, 'Sync Time', () => _runWatch(widget.state.ble.syncTime, 'Watch time synced')),
            _actionTile(Icons.vibration_rounded, const Color(0xFFFF6B35), 'Find Watch', () => _runWatch(widget.state.ble.findWatch, 'Watch is buzzing')),
            _actionTile(Icons.favorite_rounded, const Color(0xFFF43F5E), 'Measure HR', () => _runWatch(() => widget.state.ble.triggerLiveMeasure('hr'), 'Triggered HR')),
            _actionTile(Icons.bloodtype_rounded, const Color(0xFF38BDF8), 'Measure SpO2', () => _runWatch(() => widget.state.ble.triggerLiveMeasure('spo2'), 'Triggered SpO2')),
            _actionTile(Icons.psychology_rounded, const Color(0xFFC084FC), 'Stress Check', () => _runWatch(() => widget.state.ble.triggerLiveMeasure('stress'), 'Triggered Stress')),
            _actionTile(Icons.restart_alt_rounded, const Color(0xFFF59E0B), 'Reboot Watch', () => _runWatch(widget.state.ble.rebootWatch, 'Reboot command sent')),
          ],
        ),
      ],
    );
  }

  Widget _buildWeatherAndAlertsSection(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(title: 'Weather & Alerts', subtitle: 'Push live weather or test notifications'),
        ExpressiveGroupedList(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const ExpressiveIconBadge(icon: Icons.wb_sunny_rounded, size: 38, backgroundColor: Color(0x28F59E0B), foregroundColor: Color(0xFFF59E0B)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${_cityCtrl.text} • $_tempC°C', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            Text(
                              '${SmaProtocol.weatherConditions[_wxCond] ?? "Clear"} • $_humidity% RH • $_wind km/h',
                              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: _cityCtrl, decoration: const InputDecoration(labelText: 'City')),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: FilledButton.tonal(onPressed: _fetchWeather, child: const Text('Fetch Live'))),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => _runWatch(
                            () => widget.state.ble.pushWeather(
                              tempC: _tempC,
                              condition: _wxCond,
                              humidity: _humidity,
                              windKmh: _wind,
                              city: _cityCtrl.text.trim(),
                            ),
                            'Weather pushed to watch',
                          ),
                          child: const Text('Push to Watch'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Expanded(child: Text('Test Notification', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5))),
                      ExpressiveDropdown<String>(
                        width: 146,
                        icon: Icons.notifications_active_rounded,
                        value: _notifCat,
                        items: const [
                          ('whatsapp', 'WhatsApp'),
                          ('telegram', 'Telegram'),
                          ('sms', 'Messages'),
                          ('gmail', 'Gmail'),
                          ('discord', 'Discord'),
                          ('generic', 'Generic'),
                        ],
                        onChanged: (cat) => setState(() => _notifCat = cat),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: _notifTitle, decoration: const InputDecoration(labelText: 'Title'))),
                      const SizedBox(width: 8),
                      Expanded(child: TextField(controller: _notifBody, decoration: const InputDecoration(labelText: 'Message'))),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: () => _runWatch(
                        () => widget.state.ble.sendNotification(_notifTitle.text, _notifBody.text, category: _notifCat),
                        'Notification sent to watch',
                      ),
                      icon: const Icon(Icons.send_rounded, size: 17),
                      label: const Text('Send Alert'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAppCustomizationSection(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(title: 'App Customization', subtitle: 'Theme, wallpaper Material You colors & preferences'),
        ExpressiveGroupedList(
          children: [
            ExpressiveSettingTile(
              icon: Icons.brightness_auto_rounded,
              title: 'Follow System Theme',
              subtitle: 'Match Android light / dark mode automatically',
              trailing: Switch(
                value: widget.state.themeMode == ThemeMode.system,
                onChanged: (follow) => widget.state.setTheme(
                  follow
                      ? ThemeMode.system
                      : (MediaQuery.platformBrightnessOf(context) == Brightness.dark ? ThemeMode.dark : ThemeMode.light),
                ),
              ),
            ),
            if (widget.state.themeMode != ThemeMode.system)
              ExpressiveSettingTile(
                icon: widget.state.themeMode == ThemeMode.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                title: 'Dark Mode',
                subtitle: widget.state.themeMode == ThemeMode.dark ? 'Dark theme enabled' : 'Light theme enabled',
                trailing: Switch(
                  value: widget.state.themeMode == ThemeMode.dark,
                  onChanged: (dark) => widget.state.setTheme(dark ? ThemeMode.dark : ThemeMode.light),
                ),
              ),
            ExpressiveSettingTile(
              icon: Icons.watch_rounded,
              title: 'Watch Model',
              subtitle: '${widget.state.ble.device.width}×${widget.state.ble.device.height} • ${widget.state.ble.device.protocol.label}',
              trailing: ExpressiveDropdown<String>(
                width: 152,
                icon: Icons.watch_rounded,
                value: widget.state.ble.device.id,
                items: devices.values.map((d) => (d.id, d.name.replaceFirst('QCY ', ''))).toList(),
                onChanged: (id) {
                  widget.state.ble.selectProfile(getDevice(id));
                  if (widget.state.currentTemplates.isNotEmpty) {
                    widget.state.loadTemplateIntoEditor(widget.state.currentTemplates.first);
                  }
                },
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.wallpaper_rounded,
              title: 'Wallpaper Colors (Material You)',
              subtitle: 'Automatically match your device wallpaper & system accent',
              trailing: Switch(
                value: widget.state.useDynamicColor,
                onChanged: widget.state.setUseDynamicColor,
              ),
            ),
            if (!widget.state.useDynamicColor)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Manual Accent Color', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: WristForgeTheme.seedOptions.map((opt) {
                        final active = widget.state.seedColor.toARGB32() == opt.$2.toARGB32();
                        return GestureDetector(
                          onTap: () => widget.state.setSeedColor(opt.$2),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                            decoration: BoxDecoration(
                              color: active ? cs.primaryContainer : cs.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: active ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5),
                                width: active ? 2 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(width: 14, height: 14, decoration: BoxDecoration(color: opt.$2, shape: BoxShape.circle)),
                                const SizedBox(width: 6),
                                Text(
                                  opt.$1,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: active ? cs.onPrimaryContainer : cs.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ExpressiveSettingTile(
              icon: Icons.bluetooth_connected_rounded,
              title: 'Remember Last Watch',
              subtitle: 'Show one-tap reconnect card on startup',
              trailing: Switch(
                value: widget.state.autoReconnect,
                onChanged: (v) => widget.state.setAppPref(autoReconnectVal: v),
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.touch_app_rounded,
              title: 'Haptic Feedback',
              subtitle: 'Subtle tactile clicks on sliders & controls',
              trailing: Switch(
                value: widget.state.hapticsEnabled,
                onChanged: (v) => widget.state.setAppPref(hapticsVal: v),
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.terminal_rounded,
              title: 'Developer Protocol Console',
              subtitle: 'Show raw smable3 BLE frame debugger',
              trailing: Switch(
                value: widget.state.showDevConsole,
                onChanged: (v) => widget.state.setAppPref(devConsoleVal: v),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDevConsoleCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final frames = widget.state.ble.frameLog.reversed.take(8).toList();
    return ExpressiveBentoCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Raw smable3 Protocol Console', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(width: 56, child: TextField(controller: _cmdCtrl, decoration: const InputDecoration(labelText: 'CMD'))),
              const SizedBox(width: 6),
              SizedBox(width: 56, child: TextField(controller: _keyCtrl, decoration: const InputDecoration(labelText: 'KEY'))),
              const SizedBox(width: 6),
              SizedBox(width: 56, child: TextField(controller: _actCtrl, decoration: const InputDecoration(labelText: 'ACT'))),
              const SizedBox(width: 6),
              Expanded(child: TextField(controller: _hexCtrl, decoration: const InputDecoration(labelText: 'Hex'))),
              const SizedBox(width: 6),
              FilledButton(onPressed: _sendRawFrame, child: const Text('Send')),
            ],
          ),
          if (_rawReply.isNotEmpty) ...[
            const SizedBox(height: 8),
            SelectableText(_rawReply, style: const TextStyle(fontFamily: 'NotoSansMono', fontSize: 11.5)),
          ],
          if (frames.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final f in frames.take(6))
              Text(
                '[${f.direction}] ${f.keyName} (${f.length}B) ${f.hex.length > 36 ? "${f.hex.substring(0, 36)}…" : f.hex}',
                style: TextStyle(fontFamily: 'NotoSansMono', fontSize: 10.5, color: cs.onSurfaceVariant),
              ),
          ],
        ],
      ),
    );
  }

  static const String _ivoStudioUrl = 'https://ivostudio.pages.dev';
  static const String _repoUrl = 'https://github.com/user-grinch/QWatch';

  Future<void> _openUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) _snack(url);
    } catch (_) {
      _snack(url);
    }
  }

  Widget _ivoAppTile({
    required String assetPath,
    required String title,
    required String subtitle,
    required String url,
    double scale = 1.0,
  }) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => _openUrl(url),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Transform.scale(
                scale: scale,
                child: Image.asset(assetPath, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Icon(Icons.open_in_new_rounded, size: 18, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  Widget _buildEcosystemSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(title: 'More Apps by IvoStudio', subtitle: 'Other Android and cross-platform apps'),
        ExpressiveGroupedList(
          children: [
            _ivoAppTile(
              assetPath: 'assets/apps/rivo.png',
              title: 'Rivo Phone',
              subtitle: 'Phone & Contacts dialer',
              url: _ivoStudioUrl,
              scale: 1.32,
            ),
            _ivoAppTile(
              assetPath: 'assets/apps/mivo.png',
              title: 'Mivo Messages',
              subtitle: 'Private SMS & MMS app',
              url: _ivoStudioUrl,
            ),
            _ivoAppTile(
              assetPath: 'assets/apps/fivo.png',
              title: 'Fivo Files',
              subtitle: 'File manager & storage tools',
              url: _ivoStudioUrl,
            ),
            _ivoAppTile(
              assetPath: 'assets/apps/givo.png',
              title: 'Givo Gallery',
              subtitle: 'Offline photo & video gallery',
              url: _ivoStudioUrl,
              scale: 1.32,
            ),
            _ivoAppTile(
              assetPath: 'assets/apps/civo.png',
              title: 'Civo Companion',
              subtitle: 'Competitive Programming Companion',
              url: _ivoStudioUrl,
            ),
            _ivoAppTile(
              assetPath: 'assets/apps/recorder.png',
              title: 'Rivo Recorder',
              subtitle: 'High-clarity voice & audio recorder',
              url: _ivoStudioUrl,
            ),
            ExpressiveSettingTile(
              icon: Icons.language_rounded,
              title: 'IvoStudio Website',
              subtitle: 'ivostudio.pages.dev',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () => _openUrl(_ivoStudioUrl),
            ),
            ExpressiveSettingTile(
              icon: Icons.code_rounded,
              title: 'QWatch Source Code',
              subtitle: 'github.com/user-grinch/QWatch',
              trailing: const Icon(Icons.open_in_new_rounded, size: 18),
              onTap: () => _openUrl(_repoUrl),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAboutSection(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(title: 'About & Credits'),
        ExpressiveGroupedList(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const ChronoCloverLogo(size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('QWatch  v1.0.1', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text(
                          'GPL-3.0 License • Free & Ad-Free',
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const ExpressiveSettingTile(
              icon: Icons.favorite_outline_rounded,
              title: 'Credits & Open Source',
              subtitle: 'Built on DhrubaDC1/qcywatch (MIT), Flutter, universal_ble & Noto Fonts',
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Unofficial & Not Affiliated with QCY: QWatch is an independent open-source project and is not affiliated with, endorsed by, or connected to QCY or Shenzhen Hele Electronics. Watch face flashing and settings are provided as-is; use at your own risk.',
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, height: 1.5),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _actionTile(IconData icon, Color accent, String label, VoidCallback onTap) {
    return ExpressiveBentoCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      radius: 20,
      onTap: onTap,
      child: Row(
        children: [
          ExpressiveIconBadge(icon: icon, size: 34, backgroundColor: accent.withValues(alpha: 0.16), foregroundColor: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
