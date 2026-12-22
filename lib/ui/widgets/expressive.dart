import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Material 3 Expressive Connected Action Pair (e.g., Edit + Install, Save + Install).
/// Outer edges are full pill (999px); inner adjacent corners are 8px with a 3px gap.
class ExpressiveActionPair extends StatelessWidget {
  final String secondaryLabel;
  final IconData? secondaryIcon;
  final VoidCallback? onSecondary;
  final String primaryLabel;
  final IconData? primaryIcon;
  final VoidCallback? onPrimary;
  final double height;

  const ExpressiveActionPair({
    super.key,
    required this.secondaryLabel,
    this.secondaryIcon,
    required this.onSecondary,
    required this.primaryLabel,
    this.primaryIcon,
    required this.onPrimary,
    this.height = 38,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const leftRadius = BorderRadius.horizontal(left: Radius.circular(999), right: Radius.circular(8));
    const rightRadius = BorderRadius.horizontal(left: Radius.circular(8), right: Radius.circular(999));

    return SizedBox(
      height: height,
      child: Row(
        children: [
          Expanded(
            child: Material(
              color: cs.surfaceContainerHigh,
              borderRadius: leftRadius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onSecondary,
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (secondaryIcon != null) ...[
                        Icon(secondaryIcon, size: 15, color: cs.onSurfaceVariant),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        secondaryLabel,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 3),
          Expanded(
            child: Material(
              color: onPrimary == null ? cs.surfaceContainerHighest : cs.primary,
              borderRadius: rightRadius,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPrimary,
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (primaryIcon != null) ...[
                        Icon(primaryIcon, size: 15, color: onPrimary == null ? cs.onSurfaceVariant : cs.onPrimary),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        primaryLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: onPrimary == null ? cs.onSurfaceVariant : cs.onPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Material 3 Expressive Dropdown Menu built on MenuAnchor:
/// Pill trigger button + 24px rounded tonal popup surface + pill-selected item with checkmark.
class ExpressiveDropdown<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T> onChanged;
  final IconData icon;
  final double? width;
  final IconData? Function(T item)? itemIconBuilder;
  final bool iconOnly;
  final bool showActiveBadge;

  const ExpressiveDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon = Icons.filter_list_rounded,
    this.width,
    this.itemIconBuilder,
    this.iconOnly = false,
    this.showActiveBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currentLabel = items.where((e) => e.$1 == value).firstOrNull?.$2 ?? '';
    final menuW = math.max(width ?? 188, 196.0);

    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStateProperty.all(cs.surfaceContainerHigh),
        surfaceTintColor: WidgetStateProperty.all(Colors.transparent),
        elevation: WidgetStateProperty.all(10),
        maximumSize: WidgetStateProperty.all(Size(menuW + 24, 340)),
        padding: WidgetStateProperty.all(const EdgeInsets.all(6)),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.55)),
          ),
        ),
      ),
      menuChildren: items.map((item) {
        final selected = item.$1 == value;
        final leadIcon = itemIconBuilder?.call(item.$1);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 1.5),
          child: MenuItemButton(
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.all(
                selected ? cs.primaryContainer : Colors.transparent,
              ),
              foregroundColor: WidgetStateProperty.all(
                selected ? cs.onPrimaryContainer : cs.onSurface,
              ),
              shape: WidgetStateProperty.all(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              padding: WidgetStateProperty.all(
                const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            leadingIcon: leadIcon != null
                ? Icon(leadIcon, size: 17, color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant)
                : null,
            trailingIcon: selected
                ? Icon(Icons.check_rounded, size: 17, color: cs.onPrimaryContainer)
                : const SizedBox(width: 17),
            onPressed: () => onChanged(item.$1),
            child: SizedBox(
              width: menuW - (leadIcon != null ? 86 : 62),
              child: Text(
                item.$2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ),
          ),
        );
      }).toList(),
      builder: (context, controller, child) {
        if (iconOnly) {
          return Tooltip(
            message: 'Filter: $currentLabel',
            child: SizedBox(
              width: 52,
              height: 52,
              child: Material(
                color: showActiveBadge ? cs.primaryContainer : cs.surfaceContainerHigh,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => controller.isOpen ? controller.close() : controller.open(),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(
                        icon,
                        size: 21,
                        color: showActiveBadge ? cs.onPrimaryContainer : cs.onSurface,
                      ),
                      if (showActiveBadge)
                        Positioned(
                          top: 11,
                          right: 11,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: cs.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return SizedBox(
          width: width,
          height: 52,
          child: Material(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => controller.isOpen ? controller.close() : controller.open(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        currentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    AnimatedRotation(
                      turns: controller.isOpen ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 180),
                      child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Shows a Material 3 Expressive circular color wheel picker dialog.
/// Calls [onColorChanged] in real time as the user drags around the wheel.
Future<Color?> showExpressiveColorPicker(
  BuildContext context, {
  required String title,
  required Color initialColor,
  ValueChanged<Color>? onColorChanged,
}) {
  return showDialog<Color>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (ctx) => _ExpressiveColorPickerDialog(
      title: title,
      initialColor: initialColor,
      onColorChanged: onColorChanged,
    ),
  );
}

class _ExpressiveColorPickerDialog extends StatefulWidget {
  final String title;
  final Color initialColor;
  final ValueChanged<Color>? onColorChanged;

  const _ExpressiveColorPickerDialog({
    required this.title,
    required this.initialColor,
    this.onColorChanged,
  });

  @override
  State<_ExpressiveColorPickerDialog> createState() => _ExpressiveColorPickerDialogState();
}

class _ExpressiveColorPickerDialogState extends State<_ExpressiveColorPickerDialog> {
  late HSVColor _hsv;

  static const _quick = [
    Color(0xFFFFFFFF),
    Color(0xFF000000),
    Color(0xFF6366F1),
    Color(0xFF2EE8A5),
    Color(0xFFFF6B35),
    Color(0xFF38BDF8),
    Color(0xFFF43F5E),
    Color(0xFFF59E0B),
  ];

  @override
  void initState() {
    super.initState();
    _hsv = HSVColor.fromColor(widget.initialColor);
  }

  String _toHex(Color c) {
    final r = (c.r * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#$r$g$b'.toUpperCase();
  }

  void _setHsv(HSVColor next) {
    setState(() => _hsv = next);
    widget.onColorChanged?.call(next.toColor());
  }

  void _pickFromWheel(Offset localPos, double size) {
    final radius = size / 2;
    final dx = localPos.dx - radius;
    final dy = localPos.dy - radius;
    final dist = math.sqrt(dx * dx + dy * dy);
    final sat = (dist / radius).clamp(0.0, 1.0);
    var angle = math.atan2(dy, dx) * 180 / math.pi;
    if (angle < 0) angle += 360;
    final val = _hsv.value < 0.12 ? 1.0 : _hsv.value;
    _setHsv(HSVColor.fromAHSV(1, angle, sat, val));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final col = _hsv.toColor();
    const double wheelSize = 232;
    final rad = _hsv.hue * math.pi / 180;
    final thumbR = _hsv.saturation * (wheelSize / 2 - 12);
    final thumbX = wheelSize / 2 + math.cos(rad) * thumbR;
    final thumbY = wheelSize / 2 + math.sin(rad) * thumbR;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      titlePadding: const EdgeInsets.fromLTRB(22, 20, 16, 0),
      contentPadding: const EdgeInsets.fromLTRB(22, 16, 22, 8),
      title: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: col,
              shape: BoxShape.circle,
              border: Border.all(color: cs.outlineVariant, width: 1.5),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _toHex(col),
              style: TextStyle(
                fontFamily: 'NotoSansMono',
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: cs.onSurface,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Interactive Circular Color Wheel
            Center(
              child: GestureDetector(
                onTapDown: (d) => _pickFromWheel(d.localPosition, wheelSize),
                onPanUpdate: (d) => _pickFromWheel(d.localPosition, wheelSize),
                child: SizedBox(
                  width: wheelSize,
                  height: wheelSize,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CustomPaint(
                        size: const Size(wheelSize, wheelSize),
                        painter: _ColorWheelPainter(brightness: _hsv.value),
                      ),
                      Positioned(
                        left: thumbX - 13,
                        top: thumbY - 13,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: col,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.45),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Brightness Slider
            Row(
              children: [
                Icon(Icons.brightness_6_rounded, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Slider(
                    value: _hsv.value,
                    activeColor: HSVColor.fromAHSV(1, _hsv.hue, _hsv.saturation, 1).toColor(),
                    onChanged: (v) => _setHsv(_hsv.withValue(v)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Quick Dots
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _quick.map((q) {
                final active = q.toARGB32() == col.toARGB32();
                return InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _setHsv(HSVColor.fromColor(q)),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: q,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: active ? cs.primary : cs.outlineVariant,
                        width: active ? 2.5 : 1,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            widget.onColorChanged?.call(widget.initialColor);
            Navigator.pop(context);
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, col),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

class _ColorWheelPainter extends CustomPainter {
  final double brightness;
  const _ColorWheelPainter({required this.brightness});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 360° Hue Sweep
    final huePaint = Paint()
      ..shader = const SweepGradient(
        colors: [
          Color(0xFFFF0000),
          Color(0xFFFFFF00),
          Color(0xFF00FF00),
          Color(0xFF00FFFF),
          Color(0xFF0000FF),
          Color(0xFFFF00FF),
          Color(0xFFFF0000),
        ],
      ).createShader(rect);
    canvas.drawCircle(center, radius, huePaint);

    // Radial White-to-Transparent Saturation Overlay
    final satPaint = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
      ).createShader(rect);
    canvas.drawCircle(center, radius, satPaint);

    // Darken by Brightness (Value)
    if (brightness < 1.0) {
      final valPaint = Paint()..color = Colors.black.withValues(alpha: (1.0 - brightness).clamp(0.0, 1.0));
      canvas.drawCircle(center, radius, valPaint);
    }

    // Subtle outer ring
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: 0.14);
    canvas.drawCircle(center, radius - 0.75, borderPaint);
  }

  @override
  bool shouldRepaint(covariant _ColorWheelPainter old) => old.brightness != brightness;
}

/// Material 3 Expressive Connected Button Group.
/// Unselected items use subtle inner corners (8px) and rounded outer ends (28px);
/// the active item morphs smoothly into a full pill filled with Material You primary.
class ExpressiveButtonGroup<T> extends StatelessWidget {
  final List<(T, String, IconData?)> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final bool expand;

  const ExpressiveButtonGroup({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final children = List.generate(items.length, (i) {
      final (value, label, icon) = items[i];
      final isSelected = value == selected;
      final isFirst = i == 0;
      final isLast = i == items.length - 1;

      final borderRadius = isSelected
          ? BorderRadius.circular(999)
          : BorderRadius.horizontal(
              left: Radius.circular(isFirst ? 999 : 8),
              right: Radius.circular(isLast ? 999 : 8),
            );

      final btn = AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: isSelected ? cs.primary : cs.surfaceContainerHigh,
          borderRadius: borderRadius,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: borderRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onChanged(value),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: expand ? 10 : 16, vertical: 11),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[
                      Icon(
                        icon,
                        size: 16,
                        color: isSelected ? cs.onPrimary : cs.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? cs.onPrimary : cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      final spaced = Padding(
        padding: EdgeInsets.only(right: isLast ? 0 : 4),
        child: btn,
      );
      return expand ? Expanded(child: spaced) : spaced;
    });

    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: children,
    );
  }
}

/// Material 3 Expressive (M3E / Android 16) reusable component kit for WristForge.

class ExpressiveSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const ExpressiveSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Android 16 / Material 3 Expressive grouped container list:
/// Outer corners 24px, inner adjacent corners 6px, separated by 3px gaps.
class ExpressiveGroupedList extends StatelessWidget {
  final List<Widget> children;
  final Color? tileColor;

  const ExpressiveGroupedList({
    super.key,
    required this.children,
    this.tileColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = tileColor ?? cs.surfaceContainerLow;
    if (children.isEmpty) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(children.length, (i) {
        final isFirst = i == 0;
        final isLast = i == children.length - 1;
        final radius = BorderRadius.vertical(
          top: Radius.circular(isFirst ? 26 : 6),
          bottom: Radius.circular(isLast ? 26 : 6),
        );
        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 0 : 3),
          child: Material(
            color: bg,
            borderRadius: radius,
            clipBehavior: Clip.antiAlias,
            child: children[i],
          ),
        );
      }),
    );
  }
}

/// Expressive tonal icon squircle used inside grouped tiles and bento headers.
class ExpressiveIconBadge extends StatelessWidget {
  final IconData icon;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double size;

  const ExpressiveIconBadge({
    super.key,
    required this.icon,
    this.backgroundColor,
    this.foregroundColor,
    this.size = 42,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor ?? cs.primaryContainer,
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(icon, size: size * 0.5, color: foregroundColor ?? cs.onPrimaryContainer),
    );
  }
}

/// Expressive grouped setting row with tonal icon badge.
class ExpressiveSettingTile extends StatelessWidget {
  final IconData icon;
  final Color? iconBg;
  final Color? iconFg;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const ExpressiveSettingTile({
    super.key,
    required this.icon,
    this.iconBg,
    this.iconFg,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            ExpressiveIconBadge(icon: icon, backgroundColor: iconBg, foregroundColor: iconFg),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle!, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// Expressive Bento Card with rich tonal container styling.
class ExpressiveBentoCard extends StatelessWidget {
  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  const ExpressiveBentoCard({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(20),
    this.onTap,
    this.radius = 28,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: color ?? cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(radius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Concentric 3-ring Expressive Activity Gauge (Steps, Calories, Distance).
class ExpressiveConcentricRings extends StatelessWidget {
  final double stepsPct;
  final double calPct;
  final double distPct;
  final double size;
  final Widget? center;

  const ExpressiveConcentricRings({
    super.key,
    required this.stepsPct,
    required this.calPct,
    required this.distPct,
    this.size = 156,
    this.center,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(size, size),
            painter: _RingsPainter(
              values: [stepsPct, calPct, distPct],
              colors: [cs.primary, const Color(0xFFFF6B35), const Color(0xFF2EE8A5)],
            ),
          ),
          ?center,
        ],
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;

  _RingsPainter({required this.values, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    const stroke = 12.0;
    const gap = 5.0;
    final outerR = size.width / 2 - stroke / 2 - 2;

    for (int i = 0; i < values.length; i++) {
      final r = outerR - i * (stroke + gap);
      final rect = Rect.fromCircle(center: c, radius: r);
      final col = colors[i];
      canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..color = col.withValues(alpha: 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      final pct = values[i].clamp(0.02, 1.0);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * pct,
        false,
        Paint()
          ..color = col
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingsPainter old) => old.values != values;
}

/// Segmented pill sleep-stage bar (Deep / REM / Light / Awake).
class ExpressiveSleepStageBar extends StatelessWidget {
  final int deepMin;
  final int remMin;
  final int lightMin;
  final int awakeMin;

  const ExpressiveSleepStageBar({
    super.key,
    required this.deepMin,
    required this.remMin,
    required this.lightMin,
    required this.awakeMin,
  });

  @override
  Widget build(BuildContext context) {
    final total = math.max(1, deepMin + remMin + lightMin + awakeMin);
    final segments = [
      ('Deep', deepMin, const Color(0xFF4F46E5)),
      ('REM', remMin, const Color(0xFFA3E635)),
      ('Light', lightMin, const Color(0xFF38BDF8)),
      ('Awake', awakeMin, const Color(0xFFFF6B35)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 16,
            child: Row(
              children: segments.map((s) {
                final flex = math.max(s.$2 > 0 ? 1 : 0, (s.$2 * 100) ~/ total);
                if (flex == 0) return const SizedBox.shrink();
                return Expanded(
                  flex: flex,
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: s.$3,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: segments.map((s) {
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: s.$3, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text('${s.$1} ${s.$2}m', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            );
          }).toList(),
        ),
      ],
    );
  }
}

/// Visual miniature watch-screen preview card for the Face Studio "Add a Widget" gallery.
class ExpressiveWidgetPreviewCard extends StatelessWidget {
  final String kind;
  final String label;
  final String category;
  final VoidCallback onTap;

  const ExpressiveWidgetPreviewCard({
    super.key,
    required this.kind,
    required this.label,
    required this.category,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              // Miniature OLED watch screen preview
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF07090D),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                  ),
                  child: Center(child: _buildMiniGraphic()),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMiniGraphic() {
    switch (kind) {
      case 'time_digital':
        return RichText(
          text: const TextSpan(
            style: TextStyle(fontFamily: 'NotoSans', fontWeight: FontWeight.w800, fontSize: 20, color: Colors.white),
            children: [
              TextSpan(text: '10'),
              TextSpan(text: ':', style: TextStyle(color: Color(0xFFFF6B35))),
              TextSpan(text: '09'),
            ],
          ),
        );
      case 'time_stacked':
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('10', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, height: 0.95, color: Colors.white)),
            Text('09', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, height: 0.95, color: Color(0xFFA3E635))),
          ],
        );
      case 'analog_hands':
        return SizedBox(
          width: 40,
          height: 40,
          child: CustomPaint(painter: _MiniAnalogPainter()),
        );
      case 'dial_numerals':
        return const SizedBox(
          width: 42,
          height: 42,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(top: 1, child: Text('12', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFFF6B35)))),
              Positioned(bottom: 1, child: Text('6', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white70))),
              Positioned(left: 3, child: Text('9', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white70))),
              Positioned(right: 3, child: Text('3', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white70))),
            ],
          ),
        );
      case 'date':
        return const Text('12-19', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white));
      case 'weekday':
        return const Text('SAT', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFFFF9F1C), letterSpacing: 1.2));
      case 'seconds':
        return const Text(':30', style: TextStyle(fontFamily: 'NotoSansMono', fontWeight: FontWeight.w700, fontSize: 16, color: Color(0xFF38BDF8)));
      case 'ampm':
        return const Text('AM', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.white70));
      case 'steps':
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('STEPS', style: TextStyle(fontSize: 8, color: Colors.white54, fontWeight: FontWeight.w700)),
            Text('8,420', style: TextStyle(fontSize: 13, color: Color(0xFF2EE8A5), fontWeight: FontWeight.w800)),
          ],
        );
      case 'heart_rate':
        return const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.favorite_rounded, size: 13, color: Color(0xFFF43F5E)),
            SizedBox(width: 4),
            Text('74', style: TextStyle(fontSize: 15, color: Colors.white, fontWeight: FontWeight.w800)),
          ],
        );
      case 'calories':
        return const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_fire_department_rounded, size: 13, color: Color(0xFFFF6B35)),
            SizedBox(width: 3),
            Text('420', style: TextStyle(fontSize: 14, color: Colors.white, fontWeight: FontWeight.w800)),
          ],
        );
      case 'distance':
        return const Text('6.2 KM', style: TextStyle(fontSize: 12, color: Color(0xFF38BDF8), fontWeight: FontWeight.w800));
      case 'battery':
        return const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.battery_charging_full_rounded, size: 14, color: Color(0xFFA3E635)),
            SizedBox(width: 2),
            Text('86%', style: TextStyle(fontSize: 13, color: Colors.white, fontWeight: FontWeight.w800)),
          ],
        );
      case 'arc_ring':
        return const ExpressiveConcentricRings(stepsPct: 0.78, calPct: 0.62, distPct: 0.45, size: 38);
      case 'progress_bar':
        return Container(
          width: 64,
          height: 8,
          decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(999)),
          alignment: Alignment.centerLeft,
          child: Container(
            width: 46,
            height: 8,
            decoration: BoxDecoration(color: const Color(0xFF4F46E5), borderRadius: BorderRadius.circular(999)),
          ),
        );
      case 'pill_badge':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1E2B),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFF4F46E5)),
          ),
          child: const Text('ULTRA', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
        );
      default:
        return const Text('CUSTOM', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70, letterSpacing: 1.1));
    }
  }
}

class _MiniAnalogPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(c, size.width / 2 - 1, Paint()..color = Colors.white24..style = PaintingStyle.stroke..strokeWidth = 1.5);
    canvas.drawLine(c, Offset(c.dx - 8, c.dy - 7), Paint()..color = Colors.white..strokeWidth = 3..strokeCap = StrokeCap.round);
    canvas.drawLine(c, Offset(c.dx + 10, c.dy - 8), Paint()..color = const Color(0xFF2EE8A5)..strokeWidth = 2.4..strokeCap = StrokeCap.round);
    canvas.drawLine(c, Offset(c.dx, c.dy + 13), Paint()..color = const Color(0xFFFF6B35)..strokeWidth = 1.5..strokeCap = StrokeCap.round);
    canvas.drawCircle(c, 2.8, Paint()..color = const Color(0xFFFF6B35));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
