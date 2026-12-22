import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/devices.dart';
import '../../core/facekit.dart';

/// Pan recognizer that immediately claims the gesture arena so dragging a widget
/// on the watch preview never gets stolen by a parent ScrollView / ListView.
class _EagerPanGestureRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

/// Realistic smartwatch bezel preview frame supporting all QCY round & rectangular displays.
/// Optionally supports interactive tap-to-select and smooth 1:1 finger/mouse drag-to-move.
class WatchFrame extends StatefulWidget {
  final Map<String, dynamic> spec;
  final DeviceProfile device;
  final double width;
  final ui.Image? customBgImage;
  final int? selectedLayerIndex;
  final ValueChanged<int>? onLayerTapped;
  final VoidCallback? onLayerDragStart;
  final void Function(int index, double dxWatchPx, double dyWatchPx)? onLayerDragged;

  const WatchFrame({
    super.key,
    required this.spec,
    required this.device,
    this.width = 180,
    this.customBgImage,
    this.selectedLayerIndex,
    this.onLayerTapped,
    this.onLayerDragStart,
    this.onLayerDragged,
  });

  @override
  State<WatchFrame> createState() => _WatchFrameState();
}

class _WatchFrameState extends State<WatchFrame> {
  int? _draggingIndex;
  double _accumDx = 0;
  double _accumDy = 0;

  int? _hitTestLayer(Offset localPos, double screenW, double screenH) {
    final layers = (widget.spec['layers'] as List?) ?? const [];
    final wx = (localPos.dx / screenW) * widget.device.width;
    final wy = (localPos.dy / screenH) * widget.device.height;
    // Search top-most layer first with generous touch padding
    for (int i = layers.length - 1; i >= 0; i--) {
      final l = layers[i] as Map<String, dynamic>;
      if (l['visible'] == false) continue;
      final lx = ((l['x'] as num?) ?? 0).toDouble();
      final ly = ((l['y'] as num?) ?? 0).toDouble();
      final lw = ((l['w'] as num?) ?? 100).toDouble();
      final lh = ((l['h'] as num?) ?? 40).toDouble();
      if (wx >= lx - 16 && wx <= lx + lw + 16 && wy >= ly - 16 && wy <= ly + lh + 16) {
        return i;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final aspect = widget.device.height / widget.device.width;
    final screenW = widget.width - 18;
    final screenH = screenW * aspect;
    final outerRadius =
        widget.device.isRound ? widget.width / 2 : (widget.device.cornerRadius * (screenW / widget.device.width)) + 8;
    final interactive = widget.onLayerTapped != null || widget.onLayerDragged != null;

    Widget screen = Stack(
      children: [
        CustomPaint(
          size: Size(screenW, screenH),
          painter: WatchFacePainter(
            spec: widget.spec,
            device: widget.device,
            customBgImage: widget.customBgImage,
          ),
        ),
        if (widget.selectedLayerIndex != null)
          CustomPaint(
            size: Size(screenW, screenH),
            painter: _SelectionBoxPainter(
              spec: widget.spec,
              device: widget.device,
              selectedIndex: widget.selectedLayerIndex!,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
      ],
    );

    if (interactive) {
      screen = MouseRegion(
        cursor: _draggingIndex != null ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: <Type, GestureRecognizerFactory>{
            if (widget.onLayerDragged != null)
              _EagerPanGestureRecognizer: GestureRecognizerFactoryWithHandlers<_EagerPanGestureRecognizer>(
                () => _EagerPanGestureRecognizer(),
                (_EagerPanGestureRecognizer instance) {
                  instance
                    ..onDown = (d) {
                      final hit = _hitTestLayer(d.localPosition, screenW, screenH);
                      final target = hit ?? widget.selectedLayerIndex;
                      if (hit != null && hit != widget.selectedLayerIndex) {
                        widget.onLayerTapped?.call(hit);
                      }
                      _draggingIndex = target;
                      _accumDx = 0;
                      _accumDy = 0;
                    }
                    ..onStart = (_) {
                      if (_draggingIndex != null) {
                        widget.onLayerDragStart?.call();
                      }
                    }
                    ..onUpdate = (d) {
                      final idx = _draggingIndex ?? widget.selectedLayerIndex;
                      if (idx == null) return;
                      _accumDx += (d.delta.dx / screenW) * widget.device.width;
                      _accumDy += (d.delta.dy / screenH) * widget.device.height;
                      final stepX = _accumDx.truncateToDouble();
                      final stepY = _accumDy.truncateToDouble();
                      if (stepX != 0 || stepY != 0) {
                        _accumDx -= stepX;
                        _accumDy -= stepY;
                        widget.onLayerDragged?.call(idx, stepX, stepY);
                      }
                    }
                    ..onEnd = (_) {
                      _draggingIndex = null;
                    }
                    ..onCancel = () {
                      _draggingIndex = null;
                    };
                },
              )
            else if (widget.onLayerTapped != null)
              TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                () => TapGestureRecognizer(),
                (TapGestureRecognizer instance) {
                  instance.onTapUp = (d) {
                    final hit = _hitTestLayer(d.localPosition, screenW, screenH);
                    if (hit != null) widget.onLayerTapped?.call(hit);
                  };
                },
              ),
          },
          child: screen,
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: widget.width,
          height: screenH + 18,
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: const Color(0xFF171920),
            borderRadius: BorderRadius.circular(outerRadius),
            border: Border.all(color: const Color(0xFF343846), width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: screen,
        ),
        if (!widget.device.isRound)
          Container(
            width: 5,
            height: 28,
            margin: const EdgeInsets.only(bottom: 30),
            decoration: const BoxDecoration(
              color: Color(0xFF474C5E),
              borderRadius: BorderRadius.horizontal(right: Radius.circular(4)),
            ),
          ),
      ],
    );
  }
}

class _SelectionBoxPainter extends CustomPainter {
  final Map<String, dynamic> spec;
  final DeviceProfile device;
  final int selectedIndex;
  final Color color;

  const _SelectionBoxPainter({
    required this.spec,
    required this.device,
    required this.selectedIndex,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final layers = (spec['layers'] as List?) ?? const [];
    if (selectedIndex < 0 || selectedIndex >= layers.length) return;
    final l = layers[selectedIndex] as Map<String, dynamic>;
    if (l['visible'] == false) return;

    final sx = size.width / device.width;
    final sy = size.height / device.height;
    final rect = Rect.fromLTWH(
      (((l['x'] as num?) ?? 0).toDouble() * sx).clamp(0, size.width - 4),
      (((l['y'] as num?) ?? 0).toDouble() * sy).clamp(0, size.height - 4),
      (((l['w'] as num?) ?? 100).toDouble() * sx).clamp(8, size.width),
      (((l['h'] as num?) ?? 40).toDouble() * sy).clamp(8, size.height),
    );
    final rr = RRect.fromRectAndRadius(rect.inflate(2), const Radius.circular(6));
    canvas.drawRRect(
      rr,
      Paint()
        ..color = color.withValues(alpha: 0.14)
        ..style = PaintingStyle.fill,
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant _SelectionBoxPainter old) => true;
}
