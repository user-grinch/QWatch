import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/facekit.dart';
import '../widgets/expressive.dart';
import '../widgets/watch_frame.dart';

/// Watch Face Studio: Gallery, Customize editor, and My Faces.
class FaceStudioScreen extends StatefulWidget {
  final AppState state;

  const FaceStudioScreen({super.key, required this.state});

  @override
  State<FaceStudioScreen> createState() => _FaceStudioScreenState();
}

class _FaceStudioScreenState extends State<FaceStudioScreen> {
  int _editorTab = 0; // 0 = Colors, 1 = Clock & Dial, 2 = Background, 3 = Widgets
  String _widgetCategory = 'All';
  String _backdropCategory = 'All';
  int _selectedLayerIdx = 0;
  bool _comparingOriginal = false;
  bool _busy = false;
  String? _installingKey;

  int get _subTab => widget.state.studioSubTab;
  set _subTab(int v) => widget.state.setStudioSubTab(v);

  static const _widgetCatalog = [
    ('time_digital', 'Digital Clock', 'Time', 260, 84, 72),
    ('time_stacked', 'Stacked Clock', 'Time', 180, 180, 88),
    ('analog_hands', 'Analog Hands', 'Time', 340, 340, 24),
    ('dial_numerals', 'Dial Numbers', 'Time', 360, 360, 22),
    ('date', 'Date (MM-DD)', 'Time', 150, 36, 26),
    ('weekday', 'Day of Week', 'Time', 100, 34, 24),
    ('seconds', 'Seconds', 'Time', 84, 38, 28),
    ('ampm', 'AM / PM', 'Time', 64, 30, 20),
    ('steps', 'Steps', 'Health', 120, 64, 28),
    ('heart_rate', 'Heart Rate', 'Health', 100, 64, 28),
    ('calories', 'Calories', 'Health', 110, 64, 28),
    ('distance', 'Distance', 'Health', 110, 64, 28),
    ('battery', 'Battery', 'Health', 100, 64, 28),
    ('arc_ring', 'Activity Rings', 'Extras', 120, 120, 16),
    ('progress_bar', 'Progress Bar', 'Extras', 200, 14, 14),
    ('pill_badge', 'Pill Badge', 'Extras', 130, 34, 15),
    ('text', 'Custom Text', 'Extras', 180, 36, 20),
  ];

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? cs.error : null,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _installSpec(Map<String, dynamic> spec, {bool useCustomBg = false}) async {
    if (!widget.state.ble.connected) {
      _snack('Connect your QCY watch first to install a watch face.', error: true);
      return;
    }

    final key = spec['id']?.toString() ?? spec['name']?.toString() ?? '';
    setState(() {
      _busy = true;
      _installingKey = key;
    });
    try {
      await widget.state.installSpecToWatch(
        spec,
        bgImage: useCustomBg ? widget.state.customBgImage : null,
      );
      _snack('Installed to ${widget.state.ble.device.name}!');
    } catch (e) {
      _snack('Install failed: $e', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _installingKey = null;
        });
      }
    }
  }

  Future<void> _flashBinFile() async {
    if (!widget.state.ble.connected) {
      _snack('Connect your QCY watch first.', error: true);
      return;
    }
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['bin']);
    if (res == null || res.files.single.path == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await File(res.files.single.path!).readAsBytes();
      Facekit.checkContainer(bytes, device: widget.state.ble.device);
      await widget.state.ble.uploadFace(bytes);
      _snack('Flashed ${res.files.single.name} (${(bytes.length / 1024).toStringAsFixed(1)} KB)!');
    } catch (e) {
      _snack('Flash failed: $e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickPhotoBackground() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    if (res == null || res.files.single.path == null) return;
    final bytes = await File(res.files.single.path!).readAsBytes();
    await widget.state.setCustomBackgroundBytes(bytes);
    _snack('Photo background applied');
  }

  Future<void> _promptSaveFace() async {
    final ctrl = TextEditingController(text: widget.state.activeSpec?['name']?.toString() ?? 'My Custom Face');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save Watch Face'),
        content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Face Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await widget.state.saveActiveFace(name);
      _snack('Saved "$name" to My Faces');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final uploading = widget.state.ble.uploading;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ExpressiveButtonGroup<int>(
                items: const [
                  (0, 'Gallery', Icons.auto_awesome_mosaic_rounded),
                  (1, 'Edit', Icons.tune_rounded),
                  (2, 'My Faces', Icons.bookmark_rounded),
                ],
                selected: _subTab,
                onChanged: (v) => setState(() => _subTab = v),
              ),
              if (uploading && _subTab == 2)
                Container(
                  width: 220,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Installing ${(widget.state.ble.uploadProgress * 100).round()}%',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(value: widget.state.ble.uploadProgress, minHeight: 7),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (_subTab) {
            0 => _buildGallery(),
            1 => _buildCustomizer(),
            _ => _buildMyFaces(),
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 1. Gallery
  // ---------------------------------------------------------------------------

  Widget _buildGallery() {
    final cs = Theme.of(context).colorScheme;
    final all = widget.state.currentTemplates;
    final search = widget.state.gallerySearch;
    final brandFilter = widget.state.galleryBrandFilter;

    final filtered = all.where((t) {
      final name = (t['name']?.toString() ?? '').toLowerCase();
      final brand = (t['brand']?.toString() ?? '').toLowerCase();
      final isAnalog = ((t['layers'] as List?) ?? const []).any((l) => (l as Map)['kind'] == 'analog_hands');
      if (brandFilter == 'Analog' && !isAnalog) return false;
      if (brandFilter == 'Digital' && isAnalog) return false;
      if (!{'All', 'Analog', 'Digital'}.contains(brandFilter) && brand != brandFilter.toLowerCase()) return false;
      if (search.isNotEmpty && !name.contains(search.toLowerCase()) && !brand.contains(search.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    final hasFilter = search.isNotEmpty || brandFilter != 'All';

    return Column(
      children: [
        if (hasFilter)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Row(
              children: [
                if (brandFilter != 'All')
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InputChip(
                      label: Text(brandFilter, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      onDeleted: () => widget.state.setGalleryBrandFilter('All'),
                    ),
                  ),
                if (search.isNotEmpty)
                  InputChip(
                    label: Text('"$search"', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    onDeleted: () => widget.state.setGallerySearch(''),
                  ),
                const Spacer(),
                Text(
                  '${filtered.length} faces',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 500;
              final cols = (constraints.maxWidth / 228).floor().clamp(2, 6);
              return GridView.builder(
                padding: EdgeInsets.fromLTRB(narrow ? 12 : 20, 6, narrow ? 12 : 20, narrow ? 112 : 84),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: narrow ? 10 : 16,
                  crossAxisSpacing: narrow ? 10 : 16,
                  mainAxisExtent: narrow ? 268 : 300,
                ),
                itemCount: filtered.length,
                itemBuilder: (context, idx) {
                  final tpl = filtered[idx];
                  final isAnalog = ((tpl['layers'] as List?) ?? const []).any((l) => (l as Map)['kind'] == 'analog_hands');
                  return ExpressiveBentoCard(
                    padding: EdgeInsets.all(narrow ? 10 : 14),
                    radius: narrow ? 22 : 28,
                    onTap: () {
                      widget.state.loadTemplateIntoEditor(tpl);
                      setState(() {
                        _selectedLayerIdx = 0;
                        _subTab = 1;
                      });
                    },
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: isAnalog ? cs.tertiaryContainer : cs.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                isAnalog ? 'ANALOG' : 'DIGITAL',
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  color: isAnalog ? cs.onTertiaryContainer : cs.onSecondaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                tpl['brand']?.toString() ?? 'Studio',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: WatchFrame(
                                spec: tpl,
                                device: widget.state.ble.device,
                                width: 128,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          tpl['name']?.toString() ?? 'Face',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: narrow ? 12.5 : 13.5),
                        ),
                        const SizedBox(height: 8),
                        if (_busy && _installingKey == (tpl['id']?.toString() ?? tpl['name']?.toString() ?? ''))
                          Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Installing',
                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                                    ),
                                    Text(
                                      widget.state.ble.uploadProgress > 0
                                          ? '${(widget.state.ble.uploadProgress * 100).round()}%'
                                          : '…',
                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: widget.state.ble.uploadProgress > 0 ? widget.state.ble.uploadProgress : null,
                                    minHeight: 5,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          ExpressiveActionPair(
                            secondaryLabel: 'Edit',
                            onSecondary: () {
                              widget.state.loadTemplateIntoEditor(tpl);
                              setState(() {
                                _selectedLayerIdx = 0;
                                _subTab = 1;
                              });
                            },
                            primaryLabel: 'Install',
                            onPrimary: _busy ? null : () => _installSpec(tpl),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 2. Customize Studio
  // ---------------------------------------------------------------------------

  Widget _buildCustomizer() {
    final cs = Theme.of(context).colorScheme;
    final spec = _comparingOriginal ? widget.state.originalSpec : widget.state.activeSpec;
    if (spec == null) return const Center(child: Text('Select a template from the Gallery first.'));

    final previewPane = ExpressiveBentoCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      spec['name']?.toString() ?? 'Custom Face',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${widget.state.ble.device.name} • ${widget.state.ble.device.width}×${widget.state.ble.device.height}',
                      style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: 'Undo',
                onPressed: widget.state.undoStack.isEmpty ? null : widget.state.undo,
                icon: const Icon(Icons.undo_rounded, size: 18),
              ),
              const SizedBox(width: 6),
              IconButton.filledTonal(
                tooltip: 'Redo',
                onPressed: widget.state.redoStack.isEmpty ? null : widget.state.redo,
                icon: const Icon(Icons.redo_rounded, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 16),
          WatchFrame(
            spec: spec,
            device: widget.state.ble.device,
            width: 214,
            customBgImage: _comparingOriginal ? null : widget.state.customBgImage,
            selectedLayerIndex: (!_comparingOriginal && _editorTab == 3)
                ? _selectedLayerIdx.clamp(0, (((spec['layers'] as List?)?.length ?? 1) - 1).clamp(0, 999))
                : null,
            onLayerTapped: !_comparingOriginal
                ? (idx) => setState(() {
                      _selectedLayerIdx = idx;
                      _editorTab = 3;
                    })
                : null,
            onLayerDragStart: !_comparingOriginal ? widget.state.snapshotUndo : null,
            onLayerDragged: !_comparingOriginal
                ? (idx, dx, dy) {
                    if (_editorTab != 3 || _selectedLayerIdx != idx) {
                      setState(() {
                        _selectedLayerIdx = idx;
                        _editorTab = 3;
                      });
                    }
                    final dev = widget.state.ble.device;
                    widget.state.updateActiveSpec(
                      (s) {
                        final list = (s['layers'] as List?) ?? const [];
                        if (idx < 0 || idx >= list.length) return;
                        final item = list[idx] as Map<String, dynamic>;
                        final lw = ((item['w'] as num?) ?? 40).toDouble();
                        final lh = ((item['h'] as num?) ?? 24).toDouble();
                        final maxX = (dev.width - lw * 0.25).clamp(0.0, dev.width.toDouble());
                        final maxY = (dev.height - lh * 0.25).clamp(0.0, dev.height.toDouble());
                        final nx = (((item['x'] as num?) ?? 0).toDouble() + dx).clamp(0.0, maxX);
                        final ny = (((item['y'] as num?) ?? 0).toDouble() + dy).clamp(0.0, maxY);
                        item['x'] = nx.round();
                        item['y'] = ny.round();
                      },
                      recordUndo: false,
                    );
                  }
                : null,
          ),
          if (!_comparingOriginal && _editorTab == 3) ...[
            const SizedBox(height: 6),
            Text(
              'Tip: Tap or drag any widget directly on the watch',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 16),
          Builder(builder: (context) {
            final cs = Theme.of(context).colorScheme;
            const leftR = BorderRadius.horizontal(left: Radius.circular(999), right: Radius.circular(8));
            const rightR = BorderRadius.horizontal(left: Radius.circular(8), right: Radius.circular(999));
            return SizedBox(
              height: 42,
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTapDown: (_) => setState(() => _comparingOriginal = true),
                      onTapUp: (_) => setState(() => _comparingOriginal = false),
                      onTapCancel: () => setState(() => _comparingOriginal = false),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        decoration: BoxDecoration(
                          color: _comparingOriginal ? cs.primaryContainer : cs.surfaceContainerHigh,
                          borderRadius: leftR,
                        ),
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.compare_rounded,
                                size: 17,
                                color: _comparingOriginal ? cs.onPrimaryContainer : cs.primary,
                              ),
                              const SizedBox(width: 7),
                              Text(
                                _comparingOriginal ? 'Original' : 'Hold Compare',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: _comparingOriginal ? cs.onPrimaryContainer : cs.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 3),
                  Tooltip(
                    message: 'Reset to original',
                    child: Material(
                      color: cs.surfaceContainerHigh,
                      borderRadius: rightR,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: widget.state.resetToOriginal,
                        child: SizedBox(
                          width: 48,
                          height: 42,
                          child: Icon(Icons.restart_alt_rounded, size: 19, color: cs.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 10),
          ExpressiveActionPair(
            height: 44,
            secondaryLabel: 'Save',
            secondaryIcon: Icons.bookmark_add_rounded,
            onSecondary: _promptSaveFace,
            primaryLabel: 'Install',
            primaryIcon: Icons.watch_rounded,
            onPrimary: _busy ? null : () => _installSpec(widget.state.activeSpec!, useCustomBg: true),
          ),
          if (_busy || (widget.state.ble.uploadProgress > 0 && widget.state.ble.uploadProgress < 1)) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Installation',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                      ),
                      Text(
                        widget.state.ble.uploadProgress > 0
                            ? '${(widget.state.ble.uploadProgress * 100).round()}%'
                            : 'Preparing…',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: widget.state.ble.uploadProgress > 0 ? widget.state.ble.uploadProgress : null,
                      minHeight: 7,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );

    Widget buildEditorContent() => switch (_editorTab) {
          0 => _buildColorsTab(widget.state.activeSpec!),
          1 => _buildClockDialTab(widget.state.activeSpec!),
          2 => _buildBackgroundTab(widget.state.activeSpec!),
          _ => _buildWidgetsTab(widget.state.activeSpec!),
        };

    final editorTabBar = Padding(
      padding: const EdgeInsets.all(12),
      child: ExpressiveButtonGroup<int>(
        expand: true,
        items: const [
          (0, 'Colors', Icons.palette_rounded),
          (1, 'Dial', Icons.schedule_rounded),
          (2, 'Backdrop', Icons.image_rounded),
          (3, 'Widgets', Icons.widgets_rounded),
        ],
        selected: _editorTab,
        onChanged: (v) => setState(() => _editorTab = v),
      ),
    );

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth >= 900) {
          final controlsPane = ExpressiveBentoCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                editorTabBar,
                const Divider(height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: buildEditorContent(),
                  ),
                ),
              ],
            ),
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 316, child: previewPane),
                const SizedBox(width: 18),
                Expanded(child: controlsPane),
              ],
            ),
          );
        }
        // Natural single-scroll layout on phones (zero nested scroll traps!)
        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 112),
          children: [
            previewPane,
            const SizedBox(height: 12),
            ExpressiveBentoCard(
              padding: EdgeInsets.zero,
              radius: 24,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  editorTabBar,
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: buildEditorContent(),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildColorsTab(Map<String, dynamic> spec) {
    final cs = Theme.of(context).colorScheme;
    final colors = Map<String, dynamic>.from((spec['colors'] as Map?) ?? {});
    final curated = widget.state.presets.take(6).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(title: 'Curated Palettes', subtitle: 'Tap a palette to recolor the watch face'),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 210,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.55,
          ),
          itemCount: curated.length,
          itemBuilder: (context, idx) {
            final p = curated[idx];
            final bg = Facekit.parseColor(p['bg']);
            final bg2 = Facekit.parseColor(p['bg2']);
            final acc = Facekit.parseColor(p['accent']);
            final pri = Facekit.parseColor(p['primary']);
            final selected = colors['accent']?.toString().toLowerCase() == p['accent']?.toString().toLowerCase() &&
                colors['bg']?.toString().toLowerCase() == p['bg']?.toString().toLowerCase();

            return Material(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => widget.state.updateActiveSpec((s) {
                  s['colors'] = {
                    'bg': p['bg'],
                    'bg2': p['bg2'],
                    'accent': p['accent'],
                    'primary': p['primary'],
                    'secondary': p['secondary'],
                    'muted': p['muted'],
                  };
                }),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: selected ? Border.all(color: cs.primary, width: 2.2) : null,
                  ),
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Row(
                            children: [
                              Expanded(flex: 3, child: Container(color: bg)),
                              Expanded(flex: 2, child: Container(color: bg2)),
                              Expanded(flex: 3, child: Container(color: acc)),
                              Expanded(flex: 2, child: Container(color: pri)),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              p['name']?.toString() ?? 'Preset',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (selected) Icon(Icons.check_circle_rounded, size: 16, color: cs.primary),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 22),
        const ExpressiveSectionHeader(title: 'Color Roles', subtitle: 'Tap any color to open the color wheel'),
        Builder(builder: (context) {
          const roles = [
            ('accent', 'Accent'),
            ('primary', 'Primary'),
            ('secondary', 'Secondary'),
            ('bg', 'Background'),
            ('bg2', 'Glow'),
          ];

          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: roles.map((r) {
              final dotCol = Facekit.parseColor(colors[r.$1], r.$1 == 'bg' ? Colors.black : Colors.white);
              return Material(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => showExpressiveColorPicker(
                    context,
                    title: '${r.$2} Color',
                    initialColor: dotCol,
                    onColorChanged: (picked) {
                      final newHex = Facekit.colorToHex(picked);
                      widget.state.updateActiveSpec((s) {
                        final cm = Map<String, dynamic>.from((s['colors'] as Map?) ?? {});
                        cm[r.$1] = newHex;
                        s['colors'] = cm;
                      });
                    },
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.55)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: dotCol,
                            shape: BoxShape.circle,
                            border: Border.all(color: cs.outlineVariant, width: 1.5),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          r.$2,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          );
        }),
      ],
    );
  }

  Widget _buildClockDialTab(Map<String, dynamic> spec) {
    final cs = Theme.of(context).colorScheme;
    final layers = (spec['layers'] as List?) ?? const [];
    final analogIdx = layers.indexWhere((l) => (l as Map)['kind'] == 'analog_hands');
    final dialIdx = layers.indexWhere((l) => (l as Map)['kind'] == 'dial_numerals');
    final curHand = analogIdx >= 0 ? (layers[analogIdx]['hand_style']?.toString() ?? 'baton') : '';
    final curDial = dialIdx >= 0 ? (layers[dialIdx]['dial_style']?.toString() ?? 'arabic') : '';
    final dev = widget.state.ble.device;
    final sz = (dev.width * 0.88).round();

    const handStyles = [
      ('baton', 'Baton'),
      ('sword', 'Sword'),
      ('neon', 'Neon Glow'),
      ('dauphine', 'Dauphine'),
      ('skeleton', 'Skeleton'),
      ('cathedral', 'Cathedral'),
      ('alpha', 'Alpha Leaf'),
      ('mercedes', 'Diver'),
    ];

    const dialStyles = [
      ('arabic', 'Cardinal'),
      ('arabic_all', 'Full Arabic'),
      ('roman', 'Classic Roman'),
      ('roman_all', 'Full Roman'),
      ('california', 'California'),
      ('diver', 'Diver'),
      ('minimal', 'Minimal'),
      ('pilot', 'Pilot Flieger'),
      ('chrono', 'Chrono 60'),
      ('dots_ring', 'Lume Dots'),
    ];

    void selectHandStyle(String st) {
      widget.state.updateActiveSpec((s) {
        final list = s['layers'] as List;
        final idx = list.indexWhere((l) => (l as Map)['kind'] == 'analog_hands');
        if (idx >= 0) {
          list[idx]['hand_style'] = st;
        } else {
          list.add({
            'kind': 'analog_hands',
            'x': (dev.width - sz) ~/ 2,
            'y': (dev.height - sz) ~/ 2,
            'w': sz,
            'h': sz,
            'hand_style': st,
          });
        }
      });
    }

    void selectDialStyle(String st) {
      widget.state.updateActiveSpec((s) {
        final list = s['layers'] as List;
        final idx = list.indexWhere((l) => (l as Map)['kind'] == 'dial_numerals');
        if (idx >= 0) {
          list[idx]['dial_style'] = st;
        } else {
          list.insert(0, {
            'kind': 'dial_numerals',
            'x': (dev.width - sz) ~/ 2,
            'y': (dev.height - sz) ~/ 2,
            'w': sz,
            'h': sz,
            'dial_style': st,
          });
        }
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Analog Hands section + toggle
        Row(
          children: [
            const Expanded(
              child: ExpressiveSectionHeader(
                title: 'Analog Hands',
                subtitle: 'Pick a needle style or toggle hands off',
              ),
            ),
            Switch(
              value: analogIdx >= 0,
              onChanged: (enabled) {
                widget.state.updateActiveSpec((s) {
                  final list = s['layers'] as List;
                  if (enabled) {
                    list.add({
                      'kind': 'analog_hands',
                      'x': (dev.width - sz) ~/ 2,
                      'y': (dev.height - sz) ~/ 2,
                      'w': sz,
                      'h': sz,
                      'hand_style': 'baton',
                    });
                  } else {
                    list.removeWhere((l) => (l as Map)['kind'] == 'analog_hands');
                  }
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 145,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.94,
          ),
          itemCount: handStyles.length,
          itemBuilder: (context, idx) {
            final item = handStyles[idx];
            final active = analogIdx >= 0 && curHand == item.$1;
            final previewSpec = {
              'colors': spec['colors'],
              'background': const {'type': 'radial'},
              'bezel': const {'ticks': true},
              'layers': [
                {
                  'kind': 'analog_hands',
                  'x': (dev.width - sz) ~/ 2,
                  'y': (dev.height - sz) ~/ 2,
                  'w': sz,
                  'h': sz,
                  'hand_style': item.$1,
                },
              ],
            };
            return Material(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => selectHandStyle(item.$1),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: active ? Border.all(color: cs.primary, width: 2.2) : null,
                  ),
                  padding: const EdgeInsets.all(9),
                  child: Column(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: WatchFacePainter(spec: previewSpec, device: dev),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: active ? cs.primary : cs.onSurface),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 22),

        // Dial Numerals section + toggle
        Row(
          children: [
            const Expanded(
              child: ExpressiveSectionHeader(
                title: 'Dial Numerals & Markers',
                subtitle: 'Choose hour indices & chapter ring style',
              ),
            ),
            Switch(
              value: dialIdx >= 0,
              onChanged: (enabled) {
                widget.state.updateActiveSpec((s) {
                  final list = s['layers'] as List;
                  if (enabled) {
                    list.insert(0, {
                      'kind': 'dial_numerals',
                      'x': (dev.width - sz) ~/ 2,
                      'y': (dev.height - sz) ~/ 2,
                      'w': sz,
                      'h': sz,
                      'dial_style': 'arabic',
                    });
                  } else {
                    list.removeWhere((l) => (l as Map)['kind'] == 'dial_numerals');
                  }
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 145,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.94,
          ),
          itemCount: dialStyles.length,
          itemBuilder: (context, idx) {
            final item = dialStyles[idx];
            final active = dialIdx >= 0 && curDial == item.$1;
            final previewSpec = {
              'colors': spec['colors'],
              'background': const {'type': 'radial'},
              'bezel': const {},
              'layers': [
                {
                  'kind': 'dial_numerals',
                  'x': (dev.width - sz) ~/ 2,
                  'y': (dev.height - sz) ~/ 2,
                  'w': sz,
                  'h': sz,
                  'dial_style': item.$1,
                },
              ],
            };
            return Material(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => selectDialStyle(item.$1),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: active ? Border.all(color: cs.primary, width: 2.2) : null,
                  ),
                  padding: const EdgeInsets.all(9),
                  child: Column(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: WatchFacePainter(spec: previewSpec, device: dev),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: active ? cs.primary : cs.onSurface),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildBackgroundTab(Map<String, dynamic> spec) {
    final cs = Theme.of(context).colorScheme;
    final colors = Map<String, dynamic>.from((spec['colors'] as Map?) ?? {});
    final bg = Map<String, dynamic>.from((spec['background'] as Map?) ?? {});
    final bezel = Map<String, dynamic>.from((spec['bezel'] as Map?) ?? {});
    final bgType = bg['type']?.toString() ?? 'radial';
    final dim = ((bg['dim'] as num?) ?? 0.35).toDouble().clamp(0.0, 0.85);
    final blur = ((bg['blur'] as num?) ?? 0.0).toDouble().clamp(0.0, 16.0);
    final tint = ((bg['tint'] as num?) ?? 0.0).toDouble().clamp(0.0, 0.7);
    final fit = (bg['fit']?.toString() ?? 'cover');
    final angle = ((bg['angle'] as num?) ?? 135).toDouble().clamp(0.0, 360.0);
    final intensity = ((bg['intensity'] as num?) ?? 0.65).toDouble().clamp(0.05, 1.0);
    final vignette = ((bg['vignette'] as num?) ?? 0.0).toDouble().clamp(0.0, 0.85);
    final hasCustomBgCols = bg['color1'] != null || bg['color2'] != null;
    final c1 = bg['color1'] != null
        ? Facekit.parseColor(bg['color1'], Colors.black)
        : Facekit.parseColor(colors['bg'], Colors.black);
    final c2 = bg['color2'] != null
        ? Facekit.parseColor(bg['color2'], const Color(0xFF1A1E2E))
        : Facekit.parseColor(colors['bg2'], const Color(0xFF1A1E2E));

    const allStyles = [
      ('solid', 'Solid', 'Gradients'),
      ('radial', 'Radial Glow', 'Gradients'),
      ('linear', 'Linear Fade', 'Gradients'),
      ('diagonal', 'Diagonal', 'Gradients'),
      ('aurora', 'Aurora Mesh', 'Gradients'),
      ('sunset', 'Horizon Sunset', 'Gradients'),
      ('nebula', 'Deep Nebula', 'Gradients'),
      ('spotlight', 'Spotlight', 'Gradients'),
      ('duotone', 'Split Duotone', 'Gradients'),
      ('concentric', 'Radar Rings', 'Textures'),
      ('sunburst', 'Sunburst', 'Textures'),
      ('cyber_grid', 'Cyber Grid', 'Textures'),
      ('dots', 'Dot Matrix', 'Textures'),
      ('carbon', 'Carbon Weave', 'Textures'),
      ('hex_mesh', 'Honeycomb', 'Textures'),
      ('waves', 'Ocean Waves', 'Textures'),
      ('topography', 'Topography', 'Textures'),
      ('starfield', 'Starfield', 'Textures'),
      ('brushed_metal', 'Brushed Metal', 'Textures'),
      ('circuit', 'Circuit PCB', 'Textures'),
    ];

    final styles = allStyles.where((s) => _backdropCategory == 'All' || s.$3 == _backdropCategory).toList();

    void updateBg(void Function(Map<String, dynamic> b) fn) {
      widget.state.updateActiveSpec((s) {
        final b = Map<String, dynamic>.from((s['background'] as Map?) ?? {});
        fn(b);
        s['background'] = b;
      });
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: ExpressiveSectionHeader(
                title: 'Backdrop Styles',
                subtitle: '20 live procedural styles & custom photo support',
              ),
            ),
            const SizedBox(width: 8),
            ExpressiveDropdown<String>(
              width: 150,
              icon: Icons.filter_list_rounded,
              value: _backdropCategory,
              items: const [
                ('All', 'All Styles'),
                ('Gradients', 'Gradients'),
                ('Textures', 'Textures'),
              ],
              onChanged: (v) => setState(() => _backdropCategory = v),
            ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 145,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.94,
          ),
          itemCount: styles.length,
          itemBuilder: (context, idx) {
            final item = styles[idx];
            final active = bgType == item.$1 && widget.state.customBgImage == null;
            final previewSpec = {
              'colors': spec['colors'],
              'background': {
                ...bg,
                'type': item.$1,
              },
              'bezel': const {},
              'layers': const [],
            };
            return Material(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(22),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => widget.state.updateActiveSpec((s) {
                  widget.state.customBgImage = null;
                  final b = Map<String, dynamic>.from((s['background'] as Map?) ?? {});
                  b.remove('asset');
                  b['type'] = item.$1;
                  s['background'] = b;
                }),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: active ? Border.all(color: cs.primary, width: 2.2) : null,
                  ),
                  padding: const EdgeInsets.all(9),
                  child: Column(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: CustomPaint(
                            size: Size.infinite,
                            painter: WatchFacePainter(spec: previewSpec, device: widget.state.ble.device),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        item.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: active ? cs.primary : cs.onSurface),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 22),

        const ExpressiveSectionHeader(title: 'Custom Backdrop Tuning', subtitle: 'Fine-tune colors, angle, pattern strength & edge vignette'),
        ExpressiveGroupedList(
          tileColor: cs.surfaceContainerHigh,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Custom Backdrop Colors', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                      const Spacer(),
                      if (hasCustomBgCols)
                        TextButton(
                          onPressed: () => updateBg((b) {
                            b.remove('color1');
                            b.remove('color2');
                          }),
                          child: const Text('Reset'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _backdropColorPill(
                        context,
                        label: 'Base Color',
                        color: c1,
                        onPicked: (p) => updateBg((b) => b['color1'] = Facekit.colorToHex(p)),
                      ),
                      _backdropColorPill(
                        context,
                        label: 'Secondary Glow',
                        color: c2,
                        onPicked: (p) => updateBg((b) => b['color2'] = Facekit.colorToHex(p)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Gradient / Wave Angle', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      Text('${angle.round()}°', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.primary)),
                    ],
                  ),
                  Slider(
                    value: angle,
                    min: 0,
                    max: 360,
                    onChanged: (v) => updateBg((b) => b['angle'] = v.round()),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Pattern & Glow Intensity', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      Text('${(intensity * 100).round()}%', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.primary)),
                    ],
                  ),
                  Slider(
                    value: intensity,
                    min: 0.05,
                    max: 1.0,
                    onChanged: (v) => updateBg((b) => b['intensity'] = v),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('OLED Edge Vignette', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      Text('${(vignette * 100).round()}%', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.primary)),
                    ],
                  ),
                  Slider(
                    value: vignette,
                    min: 0.0,
                    max: 0.85,
                    onChanged: (v) => updateBg((b) => b['vignette'] = v),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        const ExpressiveSectionHeader(title: 'Custom Photo & Bezel', subtitle: 'Use your own wallpaper image or add precision bezel accents'),
        ExpressiveGroupedList(
          tileColor: cs.surfaceContainerHigh,
          children: [
            ExpressiveSettingTile(
              icon: Icons.photo_library_rounded,
              title: 'Custom Photo Wallpaper',
              subtitle: widget.state.customBgImage != null ? 'Custom photo active' : 'Pick any JPG, PNG, or WebP image',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.state.customBgImage != null) ...[
                    IconButton(
                      tooltip: 'Remove photo',
                      icon: Icon(Icons.close_rounded, size: 18, color: cs.error),
                      onPressed: () => widget.state.updateActiveSpec((_) {
                        widget.state.customBgImage = null;
                      }),
                    ),
                    const SizedBox(width: 4),
                  ],
                  FilledButton.tonal(onPressed: _pickPhotoBackground, child: Text(widget.state.customBgImage != null ? 'Replace' : 'Choose')),
                ],
              ),
            ),
            if (widget.state.customBgImage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text('Photo Fit', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        const Spacer(),
                        ExpressiveButtonGroup<String>(
                          items: const [
                            ('cover', 'Fill', null),
                            ('contain', 'Fit', null),
                          ],
                          selected: fit,
                          onChanged: (v) => updateBg((b) => b['fit'] = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Photo Dimming', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        Text('${(dim * 100).round()}%', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.primary)),
                      ],
                    ),
                    Slider(
                      value: dim,
                      min: 0,
                      max: 0.85,
                      onChanged: (v) => updateBg((b) => b['dim'] = v),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Photo Blur', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        Text('${blur.toStringAsFixed(1)} px', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.primary)),
                      ],
                    ),
                    Slider(
                      value: blur,
                      min: 0,
                      max: 16,
                      onChanged: (v) => updateBg((b) => b['blur'] = v),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Accent Color Tint', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                        Text('${(tint * 100).round()}%', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: cs.primary)),
                      ],
                    ),
                    Slider(
                      value: tint,
                      min: 0,
                      max: 0.7,
                      onChanged: (v) => updateBg((b) => b['tint'] = v),
                    ),
                  ],
                ),
              ),
            ExpressiveSettingTile(
              icon: Icons.radio_button_unchecked_rounded,
              title: 'Bezel Accent Ring',
              subtitle: 'Draw accent outline along the display edge',
              trailing: Switch(
                value: bezel['ring'] == true,
                onChanged: (v) => widget.state.updateActiveSpec((s) {
                  final bz = Map<String, dynamic>.from((s['bezel'] as Map?) ?? {});
                  bz['ring'] = v;
                  s['bezel'] = bz;
                }),
              ),
            ),
            ExpressiveSettingTile(
              icon: Icons.av_timer_rounded,
              title: 'Minute Bezel Ticks',
              subtitle: '60 precision markers around the dial',
              trailing: Switch(
                value: bezel['ticks'] == true,
                onChanged: (v) => widget.state.updateActiveSpec((s) {
                  final bz = Map<String, dynamic>.from((s['bezel'] as Map?) ?? {});
                  bz['ticks'] = v;
                  s['bezel'] = bz;
                }),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _backdropColorPill(
    BuildContext context, {
    required String label,
    required Color color,
    required ValueChanged<Color> onPicked,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showExpressiveColorPicker(
          context,
          title: label,
          initialColor: color,
          onColorChanged: onPicked,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.outlineVariant, width: 1.5),
                ),
              ),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWidgetsTab(Map<String, dynamic> spec) {
    final cs = Theme.of(context).colorScheme;
    final layers = (spec['layers'] as List?) ?? const [];
    final safeIdx = layers.isEmpty ? -1 : _selectedLayerIdx.clamp(0, layers.length - 1);
    final selected = safeIdx >= 0 ? (layers[safeIdx] as Map<String, dynamic>) : null;
    final dev = widget.state.ble.device;

    final filteredCatalog = _widgetCatalog.where((w) => _widgetCategory == 'All' || w.$3 == _widgetCategory).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ExpressiveSectionHeader(
          title: 'Edit Widget',
          subtitle: 'Tap a layer pill below or drag directly on the watch preview',
        ),
        if (layers.isEmpty)
          ExpressiveBentoCard(
            color: cs.surfaceContainerHigh,
            padding: const EdgeInsets.all(20),
            radius: 22,
            child: const Center(child: Text('No widgets on this face yet — tap any preview card below to add one.')),
          )
        else ...[
          // Visual Layer Strip — 1-tap selection across all active widgets
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(layers.length, (i) {
                final l = layers[i] as Map<String, dynamic>;
                final raw = (l['kind']?.toString() ?? 'widget').replaceAll('_', ' ');
                final title = raw.split(' ').map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');
                final isSelected = i == safeIdx;
                final hidden = l['visible'] == false;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: isSelected ? cs.primaryContainer : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => setState(() => _selectedLayerIdx = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: isSelected ? Border.all(color: cs.primary, width: 1.8) : null,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              hidden ? Icons.visibility_off_rounded : Icons.widgets_rounded,
                              size: 15,
                              color: isSelected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                decoration: hidden ? TextDecoration.lineThrough : null,
                                color: isSelected ? cs.onPrimaryContainer : cs.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 12),

          // Quick Action Bar: Visibility, Z-Order, Align Center, Duplicate, Delete
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: selected!['visible'] == false ? 'Show widget' : 'Hide widget',
                onPressed: () => widget.state.updateActiveSpec((s) {
                  final item = (s['layers'] as List)[safeIdx];
                  item['visible'] = item['visible'] == false;
                }),
                icon: Icon(selected['visible'] == false ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 19),
              ),
              IconButton.filledTonal(
                tooltip: 'Send backward',
                onPressed: safeIdx > 0
                    ? () {
                        widget.state.updateActiveSpec((s) {
                          final list = s['layers'] as List;
                          final item = list.removeAt(safeIdx);
                          list.insert(safeIdx - 1, item);
                        });
                        setState(() => _selectedLayerIdx = safeIdx - 1);
                      }
                    : null,
                icon: const Icon(Icons.flip_to_back_rounded, size: 18),
              ),
              IconButton.filledTonal(
                tooltip: 'Bring forward',
                onPressed: safeIdx < layers.length - 1
                    ? () {
                        widget.state.updateActiveSpec((s) {
                          final list = s['layers'] as List;
                          final item = list.removeAt(safeIdx);
                          list.insert(safeIdx + 1, item);
                        });
                        setState(() => _selectedLayerIdx = safeIdx + 1);
                      }
                    : null,
                icon: const Icon(Icons.flip_to_front_rounded, size: 18),
              ),
              IconButton.filledTonal(
                tooltip: 'Center horizontally',
                onPressed: () => widget.state.updateActiveSpec((s) {
                  final item = (s['layers'] as List)[safeIdx];
                  final lw = ((item['w'] as num?) ?? 100).round();
                  item['x'] = ((dev.width - lw) ~/ 2).clamp(0, dev.width);
                }),
                icon: const Icon(Icons.align_horizontal_center_rounded, size: 19),
              ),
              IconButton.filledTonal(
                tooltip: 'Center vertically',
                onPressed: () => widget.state.updateActiveSpec((s) {
                  final item = (s['layers'] as List)[safeIdx];
                  final lh = ((item['h'] as num?) ?? 40).round();
                  item['y'] = ((dev.height - lh) ~/ 2).clamp(0, dev.height);
                }),
                icon: const Icon(Icons.align_vertical_center_rounded, size: 19),
              ),
              IconButton.filledTonal(
                tooltip: 'Duplicate widget',
                onPressed: () {
                  widget.state.updateActiveSpec((s) {
                    final copy = jsonDecode(jsonEncode((s['layers'] as List)[safeIdx])) as Map<String, dynamic>;
                    copy['y'] = (((copy['y'] as num?) ?? 0) + 24).clamp(0, dev.height - 20);
                    (s['layers'] as List).add(copy);
                  });
                  setState(() => _selectedLayerIdx = ((widget.state.activeSpec?['layers'] as List?)?.length ?? 1) - 1);
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
              ),
              IconButton.filledTonal(
                tooltip: 'Remove widget',
                style: IconButton.styleFrom(
                  backgroundColor: cs.errorContainer.withValues(alpha: 0.65),
                  foregroundColor: cs.onErrorContainer,
                ),
                onPressed: () {
                  widget.state.updateActiveSpec((s) => (s['layers'] as List).removeAt(safeIdx));
                  setState(() => _selectedLayerIdx = (safeIdx - 1).clamp(0, 999));
                },
                icon: const Icon(Icons.delete_outline_rounded, size: 19),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Live Widget Editor Card
          ExpressiveBentoCard(
            color: cs.surfaceContainerHigh,
            padding: const EdgeInsets.all(18),
            radius: 24,
            child: LayoutBuilder(
              builder: (context, c) {
                final curFont = (selected['font']?.toString() ?? 'condensed');
                final normalizedFont = curFont == 'mono' || curFont == 'serif' ? curFont : 'condensed';
                final wCol = Facekit.parseColor(selected['color'], Colors.white);

                void nudge(int dx, int dy) {
                  widget.state.updateActiveSpec((s) {
                    final item = (s['layers'] as List)[safeIdx];
                    item['x'] = (((item['x'] as num?) ?? 0).round() + dx).clamp(0, dev.width);
                    item['y'] = (((item['y'] as num?) ?? 0).round() + dy).clamp(0, dev.height);
                  });
                }

                void snapPos(double fx, double fy) {
                  widget.state.updateActiveSpec((s) {
                    final item = (s['layers'] as List)[safeIdx];
                    final lw = ((item['w'] as num?) ?? 100).round();
                    final lh = ((item['h'] as num?) ?? 40).round();
                    item['x'] = ((dev.width - lw) * fx).round().clamp(0, dev.width);
                    item['y'] = ((dev.height - lh) * fy).round().clamp(0, dev.height);
                  });
                }

                final layoutCol = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Quick Position Presets + Precision Nudge (responsive Wrap for phones)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ActionChip(label: const Text('Top'), onPressed: () => snapPos(0.5, 0.14)),
                            ActionChip(label: const Text('Center'), onPressed: () => snapPos(0.5, 0.5)),
                            ActionChip(label: const Text('Bottom'), onPressed: () => snapPos(0.5, 0.84)),
                            ActionChip(label: const Text('Left'), onPressed: () => snapPos(0.10, 0.5)),
                            ActionChip(label: const Text('Right'), onPressed: () => snapPos(0.90, 0.5)),
                          ],
                        ),
                        // Precision ±4px Nudge buttons
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton.filledTonal(
                              tooltip: 'Nudge left',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => nudge(-4, 0),
                              icon: const Icon(Icons.chevron_left_rounded, size: 18),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'Nudge up',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => nudge(0, -4),
                              icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 18),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'Nudge down',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => nudge(0, 4),
                              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'Nudge right',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => nudge(4, 0),
                              icon: const Icon(Icons.chevron_right_rounded, size: 18),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (selected['kind'] == 'text' || selected['kind'] == 'pill_badge') ...[
                      TextFormField(
                        key: ValueKey('txt_$safeIdx'),
                        initialValue: selected['text']?.toString() ?? '',
                        decoration: InputDecoration(
                          labelText: 'Text',
                          fillColor: cs.surface,
                        ),
                        onChanged: (v) => widget.state.updateActiveSpec((s) => (s['layers'] as List)[safeIdx]['text'] = v),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Horizontal (X)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        Text('${((selected['x'] as num?) ?? 0).round()} px', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.primary)),
                      ],
                    ),
                    Slider(
                      value: ((selected['x'] as num?) ?? 0).toDouble().clamp(0, dev.width.toDouble()),
                      max: dev.width.toDouble(),
                      onChanged: (v) => widget.state.updateActiveSpec((s) => (s['layers'] as List)[safeIdx]['x'] = v.round()),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Vertical (Y)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        Text('${((selected['y'] as num?) ?? 0).round()} px', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.primary)),
                      ],
                    ),
                    Slider(
                      value: ((selected['y'] as num?) ?? 0).toDouble().clamp(0, dev.height.toDouble()),
                      max: dev.height.toDouble(),
                      onChanged: (v) => widget.state.updateActiveSpec((s) => (s['layers'] as List)[safeIdx]['y'] = v.round()),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Size', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        Text('${((selected['font_size'] as num?) ?? 32).round()} px', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: cs.primary)),
                      ],
                    ),
                    Slider(
                      value: ((selected['font_size'] as num?) ?? 32).toDouble().clamp(10, 140),
                      min: 10,
                      max: 140,
                      onChanged: (v) => widget.state.updateActiveSpec((s) => (s['layers'] as List)[safeIdx]['font_size'] = v.round()),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 240,
                          child: ExpressiveButtonGroup<String>(
                            expand: true,
                            items: const [
                              ('condensed', 'Sans', null),
                              ('mono', 'Mono', null),
                              ('serif', 'Serif', null),
                            ],
                            selected: normalizedFont,
                            onChanged: (f) => widget.state.updateActiveSpec((s) => (s['layers'] as List)[safeIdx]['font'] = f),
                          ),
                        ),
                        Material(
                          color: cs.surface,
                          borderRadius: BorderRadius.circular(999),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => showExpressiveColorPicker(
                              context,
                              title: 'Widget Color',
                              initialColor: wCol,
                              onColorChanged: (picked) => widget.state.updateActiveSpec(
                                (s) => (s['layers'] as List)[safeIdx]['color'] = Facekit.colorToHex(picked),
                              ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: wCol,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: cs.outlineVariant, width: 1.5),
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  const Text('Color', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                );

                return layoutCol;
              },
            ),
          ),
        ],

        const SizedBox(height: 22),
        ExpressiveSectionHeader(
          title: 'Add a Widget',
          subtitle: 'Tap any live preview card to add it to your watch face',
          trailing: ExpressiveButtonGroup<String>(
            items: const [
              ('All', 'All', null),
              ('Time', 'Time', null),
              ('Health', 'Health', null),
              ('Extras', 'Extras', null),
            ],
            selected: _widgetCategory,
            onChanged: (cat) => setState(() => _widgetCategory = cat),
          ),
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 155,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.12,
          ),
          itemCount: filteredCatalog.length,
          itemBuilder: (context, idx) {
            final w = filteredCatalog[idx];
            return ExpressiveWidgetPreviewCard(
              kind: w.$1,
              label: w.$2,
              category: w.$3,
              onTap: () {
                widget.state.updateActiveSpec((s) {
                  (s['layers'] as List).add({
                    'kind': w.$1,
                    'x': (dev.width - w.$4) ~/ 2,
                    'y': (dev.height - w.$5) ~/ 2,
                    'w': w.$4,
                    'h': w.$5,
                    'font_size': w.$6,
                    if (w.$1 == 'text') 'text': 'QWATCH',
                    if (w.$1 == 'pill_badge') 'text': 'ULTRA',
                  });
                });
                setState(() => _selectedLayerIdx = ((widget.state.activeSpec?['layers'] as List?)?.length ?? 1) - 1);
                _snack('Added ${w.$2} widget');
              },
            );
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // 3. My Faces & Raw .bin Flasher
  // ---------------------------------------------------------------------------

  Widget _buildMyFaces() {
    final saved = widget.state.savedFaces;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        ExpressiveGroupedList(
          children: [
            ExpressiveSettingTile(
              icon: Icons.file_upload_rounded,
              title: 'Flash Compiled .bin Watch Face',
              subtitle: 'Validates SMA container, RLE565 & raw RGB565 needles before BLE upload',
              trailing: FilledButton(
                onPressed: _busy ? null : _flashBinFile,
                child: const Text('Pick .bin'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        const ExpressiveSectionHeader(title: 'Saved Faces', subtitle: 'Stored locally on this device'),
        if (saved.isEmpty)
          const ExpressiveBentoCard(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('No saved faces yet. Customize any template and tap Save!')),
          )
        else
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: saved.map((f) {
              final spec = f['spec'] as Map<String, dynamic>;
              return SizedBox(
                width: 215,
                child: ExpressiveBentoCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      WatchFrame(spec: spec, device: widget.state.ble.device, width: 130),
                      const SizedBox(height: 10),
                      Text(f['name']?.toString() ?? 'Saved Face', style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      ExpressiveActionPair(
                        secondaryLabel: 'Edit',
                        onSecondary: () {
                          widget.state.loadTemplateIntoEditor(spec);
                          setState(() => _subTab = 1);
                        },
                        primaryLabel: 'Install',
                        onPrimary: _busy ? null : () => _installSpec(spec),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }
}
