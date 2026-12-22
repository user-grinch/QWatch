import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/ble_client.dart';
import '../../core/devices.dart';
import '../widgets/chrono_logo.dart';
import '../widgets/expressive.dart';
import '../widgets/watch_frame.dart';

/// Onboarding and BLE connection screen.
/// Features a live GS2 + GT2 watch face showcase, grouped BLE discovery,
/// theme switcher, and a clean, non-alarming unofficial disclaimer.
class ConnectScreen extends StatefulWidget {
  final AppState state;
  final VoidCallback onEnterStudio;

  const ConnectScreen({super.key, required this.state, required this.onEnterStudio});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  bool _scanning = false;
  bool _showOtherDevices = false;
  bool _hasScanned = false;
  List<ScannedWatch> _results = [];
  String? _error;

  String _friendlyError(Object error) {
    final msg = error.toString().toLowerCase();
    if (msg.contains('unknown characteristic') || msg.contains('nus characteristic') || msg.contains('service not ready')) {
      return "Your watch didn't finish setting up Bluetooth. Turn off Bluetooth on your phone, wake the watch screen, and try again.";
    }
    if (msg.contains('timeout') || msg.contains('timed out')) {
      return "Connection timed out. Make sure your watch is awake, close by, and disconnected from your phone.";
    }
    if (msg.contains('already connecting')) {
      return "Already connecting to your watch — please wait a moment.";
    }
    if (msg.contains('login rejected')) {
      return "Your watch declined the connection. Try restarting your watch and connecting again.";
    }
    if (msg.contains('permission')) {
      return "Bluetooth permission is needed to find and connect to your watch.";
    }
    return "Couldn't connect to your watch. Make sure it's nearby and disconnected from your phone, then try again.";
  }

  Future<void> _scan() async {
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      final list = await widget.state.ble.scan(timeout: const Duration(seconds: 6));
      if (mounted) {
        setState(() {
          _results = list;
          _hasScanned = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _connect(String id, {String? name}) async {
    setState(() => _error = null);
    try {
      await widget.state.connectWatch(id, name: name);
      if (mounted) widget.onEnterStudio();
    } catch (e) {
      if (mounted) setState(() => _error = _friendlyError(e));
    }
  }

  void _showHelpDialog() {
    final cs = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Having trouble connecting?'),
        content: Text(
          '• Turn off Bluetooth on your phone temporarily — your watch can only connect to one device at a time.\n'
          '• Tap the watch screen so it wakes up while scanning.\n'
          '• Keep the watch close to this device.'
          '${(!kIsWeb && Platform.isLinux) ? '\n\nLinux setup: enable Experimental = true in /etc/bluetooth/main.conf and restart Bluetooth.' : ''}',
          style: TextStyle(fontSize: 13, height: 1.5, color: cs.onSurfaceVariant),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it')),
        ],
      ),
    );
  }

  String _signalLabel(int rssi) {
    if (rssi > -60) return 'Strong signal';
    if (rssi > -80) return 'Nearby';
    return 'Weak signal';
  }

  Map<String, dynamic>? _pickShowcaseSpec(String devId, {bool preferAnalog = false}) {
    final list = widget.state.templatesByDevice[devId] ?? const [];
    if (list.isEmpty) return null;
    if (preferAnalog) {
      for (final t in list) {
        final isAnalog = ((t['layers'] as List?) ?? const []).any((l) => (l as Map)['kind'] == 'analog_hands');
        if (isAnalog) return t;
      }
    }
    return list.length > 2 ? list[2] : list.first;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        children: [
          // Subtle ambient radial glow backdrop
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.0, -0.45),
                    radius: 0.95,
                    colors: [
                      cs.primary.withValues(alpha: isDark ? 0.16 : 0.10),
                      cs.surface.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),

          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 820;

                return Column(
                  children: [
                    // Minimal Top Header Bar (desktop shows left brand; mobile shows centered brand inside scroll)
                    if (wide)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(28, 18, 24, 8),
                        child: Row(
                          children: [
                            const ChronoCloverLogo(size: 36),
                            const SizedBox(width: 12),
                            Text(
                              'QWatch',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                  ),
                            ),
                          ],
                        ),
                      ),

                    // Main Content
                    Expanded(
                      child: wide
                          ? Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(28, 12, 28, 24),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 1040),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Expanded(flex: 5, child: _buildHeroShowcase(context)),
                                      const SizedBox(width: 44),
                                      Expanded(flex: 5, child: _buildConnectPanel(context, compact: false)),
                                    ],
                                  ),
                                ),
                              ),
                            )
                          : SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildMobileHero(context),
                                  const SizedBox(height: 16),
                                  _buildConnectPanel(context, compact: true),
                                ],
                              ),
                            ),
                    ),

                    // Clean, subtle disclaimer footer
                    Padding(
                      padding: EdgeInsets.fromLTRB(20, 4, 20, wide ? 14 : 10),
                      child: Text(
                        'Unofficial open-source project • Not affiliated with QCY • Use at your own risk.',
                        style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant.withValues(alpha: 0.78)),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileHero(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final gs2Spec = _pickShowcaseSpec('gs2', preferAnalog: true);
    final gt2Spec = _pickShowcaseSpec('gt2', preferAnalog: false);

    return Column(
      children: [
        // Brand row
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const ChronoCloverLogo(size: 30),
            const SizedBox(width: 9),
            Text(
              'QWatch',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Perfectly centered fanned dual-watch showcase
        if (gs2Spec != null)
          SizedBox(
            width: 232,
            height: 152,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (gt2Spec != null)
                  Positioned(
                    right: 10,
                    top: 18,
                    child: Transform.rotate(
                      angle: 0.08,
                      child: Opacity(
                        opacity: 0.94,
                        child: WatchFrame(
                          spec: gt2Spec,
                          device: gt2Device,
                          width: 108,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 12,
                  top: 0,
                  child: Transform.rotate(
                    angle: -0.05,
                    child: WatchFrame(
                      spec: gs2Spec,
                      device: gs2Device,
                      width: 112,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),

        Text(
          'Your QCY watch, unleashed.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          'Custom faces, health tracking, and settings stored locally.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildHeroShowcase(BuildContext context, {bool compact = false}) {
    final cs = Theme.of(context).colorScheme;
    final gs2Spec = _pickShowcaseSpec('gs2', preferAnalog: true);
    final gt2Spec = _pickShowcaseSpec('gt2', preferAnalog: false);

    return Column(
      crossAxisAlignment: compact ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          'Your QCY watch,\nwithout the clutter.',
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: (compact
                  ? Theme.of(context).textTheme.headlineLarge
                  : Theme.of(context).textTheme.displaySmall)
              ?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: -1.4,
            height: 1.06,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Create custom watch faces, track health and sleep, and manage watch settings with no account required.',
          textAlign: compact ? TextAlign.center : TextAlign.start,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.5,
              ),
        ),
        const SizedBox(height: 22),

        // Live fanned watch preview
        if (gs2Spec != null)
          SizedBox(
            height: compact ? 185 : 238,
            child: Stack(
              alignment: compact ? Alignment.center : Alignment.centerLeft,
              clipBehavior: Clip.none,
              children: [
                if (gt2Spec != null)
                  Positioned(
                    left: compact ? null : 148,
                    right: compact ? 22 : null,
                    top: compact ? 26 : 34,
                    child: Transform.rotate(
                      angle: 0.09,
                      child: Opacity(
                        opacity: 0.92,
                        child: WatchFrame(
                          spec: gt2Spec,
                          device: gt2Device,
                          width: compact ? 124 : 162,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: compact ? 22 : 0,
                  top: 0,
                  child: Transform.rotate(
                    angle: -0.05,
                    child: WatchFrame(
                      spec: gs2Spec,
                      device: gs2Device,
                      width: compact ? 132 : 168,
                    ),
                  ),
                ),
              ],
            ),
          ),

        const SizedBox(height: 20),
        Wrap(
          alignment: compact ? WrapAlignment.center : WrapAlignment.start,
          spacing: 8,
          runSpacing: 8,
          children: [
            _featurePill(cs, Icons.palette_rounded, '104+ Watch Faces'),
            _featurePill(cs, Icons.favorite_rounded, 'Health & Sleep'),
            _featurePill(cs, Icons.lock_outline_rounded, '100% Local'),
          ],
        ),
      ],
    );
  }

  Widget _featurePill(ColorScheme cs, IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: cs.primary),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _buildConnectPanel(BuildContext context, {bool compact = false}) {
    final cs = Theme.of(context).colorScheme;
    final last = widget.state.lastWatch;
    final hasLast = (last['device_id']?.toString().isNotEmpty ?? false);
    final qcyDevices = _results.where((d) => d.isQcy).toList();
    final otherDevices = _results.where((d) => !d.isQcy).toList();

    return ExpressiveBentoCard(
      color: cs.surfaceContainerLow,
      radius: compact ? 28 : 32,
      padding: EdgeInsets.all(compact ? 18 : 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Connect your watch',
            style: (compact ? Theme.of(context).textTheme.titleLarge : Theme.of(context).textTheme.headlineSmall)?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Keep your watch nearby and tap scan to connect.',
            style: TextStyle(fontSize: compact ? 12.5 : 13, color: cs.onSurfaceVariant, height: 1.35),
          ),
          SizedBox(height: compact ? 14 : 18),

          // Primary Full-Width Scan CTA
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              onPressed: _scanning || widget.state.ble.connecting ? null : _scan,
              icon: _scanning
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.6, color: cs.primary),
                    )
                  : const Icon(Icons.bluetooth_searching_rounded, size: 20),
              label: Text(
                _scanning ? 'Scanning…' : 'Scan for Watch',
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),

          // One-tap Reconnect Card
          if (hasLast) ...[
            const SizedBox(height: 12),
            Builder(builder: (context) {
              final isConnectingLast = widget.state.ble.connecting &&
                  widget.state.ble.deviceId == last['device_id'].toString().toUpperCase();
              return Material(
                color: cs.primaryContainer.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: widget.state.ble.connecting
                      ? null
                      : () => _connect(last['device_id'].toString(), name: last['name']?.toString()),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        ExpressiveIconBadge(
                          icon: Icons.bolt_rounded,
                          size: 38,
                          backgroundColor: cs.primary,
                          foregroundColor: cs.onPrimary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Reconnect ${last['name'] ?? 'Last Watch'}',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                              ),
                              Text(
                                isConnectingLast ? 'Connecting…' : 'Tap to connect your saved watch',
                                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        if (isConnectingLast)
                          SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2.8, color: cs.primary),
                          )
                        else
                          Icon(Icons.arrow_forward_rounded, size: 18, color: cs.primary),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],

          // Error Banner
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.errorContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.error_outline_rounded, size: 18, color: cs.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_error!, style: TextStyle(color: cs.onErrorContainer, fontSize: 12))),
                ],
              ),
            ),
          ],

          // Discovered QCY Devices
          if (qcyDevices.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text(
              'QCY Watches Found',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            ExpressiveGroupedList(
              tileColor: cs.surfaceContainerHigh,
              children: qcyDevices.map((d) => _deviceTile(cs, d)).toList(),
            ),
          ] else if (_hasScanned && !_scanning) ...[
            const SizedBox(height: 16),
            Text(
              'No QCY watches detected yet. Make sure the watch is awake and disconnected from your phone.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],

          // Collapsible Other Bluetooth Devices (keeps phones like "realme 5 Pro" tucked away)
          if (otherDevices.isNotEmpty) ...[
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _showOtherDevices = !_showOtherDevices),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _showOtherDevices
                          ? 'Hide other Bluetooth devices'
                          : 'Show ${otherDevices.length} other Bluetooth device${otherDevices.length == 1 ? '' : 's'}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _showOtherDevices ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
            if (_showOtherDevices) ...[
              const SizedBox(height: 6),
              ExpressiveGroupedList(
                tileColor: cs.surfaceContainer,
                children: otherDevices.map((d) => _deviceTile(cs, d)).toList(),
              ),
            ],
          ],

          const SizedBox(height: 18),
          const Divider(height: 1),
          const SizedBox(height: 14),

          // Secondary Offline Studio Entry
          SizedBox(
            height: 44,
            child: OutlinedButton.icon(
              onPressed: widget.onEnterStudio,
              icon: const Icon(Icons.palette_outlined, size: 18),
              label: const Text('Browse Watch Faces First'),
            ),
          ),

          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: _showHelpDialog,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: cs.onSurfaceVariant,
              ),
              child: const Text('Having trouble connecting?', style: TextStyle(fontSize: 12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deviceTile(ColorScheme cs, ScannedWatch d) {
    final signalIcon = d.rssi > -60
        ? Icons.signal_cellular_4_bar_rounded
        : (d.rssi > -80 ? Icons.signal_cellular_alt_2_bar_rounded : Icons.signal_cellular_alt_1_bar_rounded);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        children: [
          ExpressiveIconBadge(
            icon: d.isQcy ? Icons.watch_rounded : Icons.bluetooth_rounded,
            size: 40,
            backgroundColor: d.isQcy ? cs.primaryContainer : cs.surfaceContainerHighest,
            foregroundColor: d.isQcy ? cs.primary : cs.onSurfaceVariant,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        d.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                    ),
                    if (d.isConnectedSystem) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: cs.secondaryContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Paired',
                          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: cs.onSecondaryContainer),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(signalIcon, size: 13, color: cs.onSurfaceVariant),
                    const SizedBox(width: 5),
                    Text(
                      _signalLabel(d.rssi),
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              visualDensity: VisualDensity.compact,
            ),
            onPressed: widget.state.ble.connecting ? null : () => _connect(d.deviceId, name: d.name),
            child: (widget.state.ble.connecting && widget.state.ble.deviceId == d.deviceId.toUpperCase())
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: cs.primary),
                  )
                : const Text('Connect', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
