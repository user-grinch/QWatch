import 'dart:ui' as ui;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'core/app_state.dart';
import 'ui/screens/connect_screen.dart';
import 'ui/screens/controls_screen.dart';
import 'ui/screens/face_studio_screen.dart';
import 'ui/screens/health_screen.dart';
import 'ui/screens/search_faces_screen.dart';
import 'ui/screens/workouts_screen.dart';
import 'ui/theme.dart';
import 'ui/widgets/chrono_logo.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WristForgeApp());
}

class WristForgeApp extends StatefulWidget {
  const WristForgeApp({super.key});

  @override
  State<WristForgeApp> createState() => _WristForgeAppState();
}

class _WristForgeAppState extends State<WristForgeApp> {
  final AppState _state = AppState();
  final PageController _pageCtrl = PageController();
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  bool _enteredDashboard = false;
  bool _splashReady = false;
  bool _navBarVisible = true;
  int _navIndex = 0;
  final List<int> _navHistory = [];

  @override
  void initState() {
    super.initState();
    _state.addListener(_onUpdate);
    _boot();
  }

  Future<void> _boot() async {
    await Future.wait([
      _state.init(),
      Future.delayed(const Duration(milliseconds: 650)),
    ]);
    if (mounted) setState(() => _splashReady = true);
  }

  @override
  void dispose() {
    _state.removeListener(_onUpdate);
    _pageCtrl.dispose();
    super.dispose();
  }

  void _selectNav(int index, {bool animate = true, bool recordHistory = true}) {
    if (recordHistory && index != _navIndex) {
      _navHistory.add(_navIndex);
      if (_navHistory.length > 20) _navHistory.removeAt(0);
    }
    setState(() {
      _navIndex = index;
      _navBarVisible = true;
    });
    if (index != 0 && _state.gallerySearchOpen) {
      _state.setGallerySearchOpen(false);
    }
    if (_pageCtrl.hasClients && _pageCtrl.page?.round() != index) {
      if (animate) {
        _pageCtrl.animateToPage(
          index,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      } else {
        _pageCtrl.jumpToPage(index);
      }
    }
  }

  void _handleDashboardBack() {
    // 1. Inside Studio (Edit / My Faces) -> go back to Gallery first
    if (_navIndex == 0 && _state.studioSubTab != 0) {
      _state.setStudioSubTab(0);
      setState(() => _navBarVisible = true);
      return;
    }
    // 2. Pop previous nav tab from history
    while (_navHistory.isNotEmpty) {
      final prev = _navHistory.removeLast();
      if (prev != _navIndex) {
        _selectNav(prev, recordHistory: false);
        return;
      }
    }
    // 3. Fallback to Studio (index 0)
    if (_navIndex != 0) {
      _selectNav(0, recordHistory: false);
    }
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return MaterialApp(
          navigatorKey: _navigatorKey,
          title: 'QWatch',
          debugShowCheckedModeBanner: false,
          themeMode: _state.themeMode,
          theme: WristForgeTheme.build(
            Brightness.light,
            seedColor: _state.seedColor,
            dynamicScheme: _state.useDynamicColor ? lightDynamic : null,
          ),
          darkTheme: WristForgeTheme.build(
            Brightness.dark,
            seedColor: _state.seedColor,
            dynamicScheme: _state.useDynamicColor ? darkDynamic : null,
          ),
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 360),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: (!_state.initialized || !_splashReady)
                ? const _QWatchSplashScreen(key: ValueKey('splash'))
                : (!_enteredDashboard && !_state.ble.connected)
                    ? ConnectScreen(
                        key: const ValueKey('connect'),
                        state: _state,
                        onEnterStudio: () => setState(() => _enteredDashboard = true),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('dashboard'),
                        child: _buildDashboardShell(),
                      ),
          ),
        );
      },
    );
  }

  Widget _buildDashboardShell() {
    final destinations = const [
      (Icons.palette_outlined, Icons.palette_rounded, 'Studio'),
      (Icons.favorite_outline_rounded, Icons.favorite_rounded, 'Health'),
      (Icons.directions_run_outlined, Icons.directions_run_rounded, 'Workouts'),
      (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
    ];

    final pages = [
      FaceStudioScreen(state: _state),
      HealthScreen(state: _state),
      WorkoutsScreen(state: _state),
      ControlsScreen(state: _state),
    ];

    final body = switch (_navIndex) {
      0 => pages[0],
      1 => pages[1],
      2 => pages[2],
      _ => pages[3],
    };

    final canPopRoot = _navIndex == 0 && _state.studioSubTab == 0;

    return PopScope(
      canPop: canPopRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleDashboardBack();
      },
      child: LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        final cs = Theme.of(context).colorScheme;

        final appBar = AppBar(
          leadingWidth: 52,
          leading: const Padding(
            padding: EdgeInsets.only(left: 14),
            child: Center(child: ChronoCloverLogo(size: 32)),
          ),
          title: const Text('QWatch'),
          actions: [
            // Watch Connection Pill
            ActionChip(
              avatar: Icon(
                _state.ble.connected ? Icons.bluetooth_connected_rounded : Icons.bluetooth_disabled_rounded,
                size: 16,
                color: _state.ble.connected ? const Color(0xFF2EE8A5) : cs.onSurfaceVariant,
              ),
              label: Text(
                _state.ble.connected
                    ? (constraints.maxWidth < 480
                        ? '${_state.ble.device.id.toUpperCase()} • ${_state.ble.battery}%'
                        : '${_state.ble.deviceName ?? _state.ble.device.name} • ${_state.ble.battery}%')
                    : (constraints.maxWidth < 480 ? 'Connect' : 'Connect Watch'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              onPressed: () {
                if (_state.ble.connected) {
                  _state.ble.disconnect();
                } else {
                  setState(() => _enteredDashboard = false);
                }
              },
            ),
            const SizedBox(width: 12),
          ],
        );

        if (wide) {
          return Scaffold(
            appBar: appBar,
            body: Stack(
              children: [
                Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _navIndex,
                      onDestinationSelected: (i) => _selectNav(i, animate: false),
                      extended: constraints.maxWidth >= 1120,
                      destinations: destinations
                          .map((d) => NavigationRailDestination(
                                icon: Icon(d.$1),
                                selectedIcon: Icon(d.$2),
                                label: Text(d.$3),
                              ))
                          .toList(),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(child: body),
                  ],
                ),
                if (_navIndex == 0 && _state.studioSubTab == 0)
                  Positioned(
                    right: 22,
                    bottom: 22,
                    child: _buildSearchFab(context),
                  ),
              ],
            ),
          );
        }

        // Mobile: iOS-style floating pill bottom navigation bar + detached Search FAB on the far right
        // Automatically hides when scrolling down through content and reappears when scrolling back.
        return Scaffold(
          appBar: appBar,
          extendBody: true,
          body: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.metrics.axis != Axis.vertical) return false;
                  if (notification is UserScrollNotification) {
                    if (notification.direction == ScrollDirection.reverse && _navBarVisible) {
                      setState(() => _navBarVisible = false);
                    } else if (notification.direction == ScrollDirection.forward && !_navBarVisible) {
                      setState(() => _navBarVisible = true);
                    }
                  } else if (notification is ScrollUpdateNotification) {
                    final delta = notification.scrollDelta ?? 0;
                    if (notification.metrics.pixels <= 8 && !_navBarVisible) {
                      setState(() => _navBarVisible = true);
                    } else if (delta > 10 && _navBarVisible) {
                      setState(() => _navBarVisible = false);
                    } else if (delta < -10 && !_navBarVisible) {
                      setState(() => _navBarVisible = true);
                    }
                  }
                  return false;
                },
                child: PageView(
                  controller: _pageCtrl,
                  onPageChanged: (i) {
                    if (i != _navIndex) {
                      _navHistory.add(_navIndex);
                      if (_navHistory.length > 20) _navHistory.removeAt(0);
                    }
                    setState(() {
                      _navIndex = i;
                      _navBarVisible = true;
                    });
                  },
                  children: pages,
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: SafeArea(
                  top: false,
                  child: IgnorePointer(
                    ignoring: !_navBarVisible,
                    child: AnimatedSlide(
                      offset: _navBarVisible ? Offset.zero : const Offset(0, 1.45),
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: _navBarVisible ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: _buildIosFloatingNavRow(context, destinations),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
              ),
            ],
          ),
        );
      },
      ),
    );
  }

  void _openSearchPage(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SearchFacesScreen(
          state: _state,
          onEditFace: () {
            _state.setStudioSubTab(1);
            _selectNav(0);
          },
        ),
      ),
    );
  }

  Widget _buildIosFloatingNavRow(
    BuildContext context,
    List<(IconData, IconData, String)> destinations, {
    Key? key,
  }) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glassBg = (isDark ? cs.surfaceContainerHigh : cs.surfaceContainerLowest).withValues(alpha: 0.84);
    final borderCol = cs.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65);

    return Row(
      key: key,
      children: [
        // Main Floating Pill Nav Bar
        Expanded(
          child: Container(
            height: 62,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.14),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                  decoration: BoxDecoration(
                    color: glassBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: borderCol, width: 1),
                  ),
                  child: Row(
                    children: List.generate(destinations.length, (i) {
                      final d = destinations[i];
                      final selected = _navIndex == i;
                      return Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _selectNav(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            decoration: BoxDecoration(
                              color: selected ? cs.primaryContainer : Colors.transparent,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  selected ? d.$2 : d.$1,
                                  size: 21,
                                  color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  d.$3,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                    color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),

        // Segmented Detached Search FAB on the far right (iOS style)
        _buildSearchFab(context),
      ],
    );
  }

  Widget _buildSearchFab(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasActiveFilter = _state.gallerySearch.isNotEmpty || _state.galleryBrandFilter != 'All';
    final glassBg = (hasActiveFilter
            ? cs.primaryContainer
            : (isDark ? cs.surfaceContainerHigh : cs.surfaceContainerLowest))
        .withValues(alpha: 0.90);

    return Container(
      width: 62,
      height: 62,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.14),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: Material(
            color: glassBg,
            shape: CircleBorder(
              side: BorderSide(
                color: hasActiveFilter
                    ? cs.primary.withValues(alpha: 0.65)
                    : cs.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65),
                width: 1,
              ),
            ),
            child: InkWell(
              onTap: () => _openSearchPage(context),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 25,
                    color: hasActiveFilter ? cs.onPrimaryContainer : cs.onSurface,
                  ),
                  if (hasActiveFilter)
                    Positioned(
                      top: 14,
                      right: 14,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimal animated splash screen showing only the gently pulsing QWatch logo.
class _QWatchSplashScreen extends StatefulWidget {
  const _QWatchSplashScreen({super.key});

  @override
  State<_QWatchSplashScreen> createState() => _QWatchSplashScreenState();
}

class _QWatchSplashScreenState extends State<_QWatchSplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.92, end: 1.06).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: Center(
        child: ScaleTransition(
          scale: _pulse,
          child: const ChronoCloverLogo(size: 88),
        ),
      ),
    );
  }
}
