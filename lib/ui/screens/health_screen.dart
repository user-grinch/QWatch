import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/app_state.dart';
import '../../core/storage.dart';
import '../widgets/expressive.dart';

/// Balanced, compact Activity & Sleep Dashboard:
/// - Compact 7-day interactive week strip at the top
/// - Hero Activity Rings + 7-Day Steps Bar Chart + Vitals + Sleep in the main area
/// - Compact fixed-width monthly calendar sidebar (never giant empty squares)
class HealthScreen extends StatefulWidget {
  final AppState state;

  const HealthScreen({super.key, required this.state});

  @override
  State<HealthScreen> createState() => _HealthScreenState();
}

class _HealthScreenState extends State<HealthScreen> {
  DateTime _visibleMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String _selectedDay = DateFormat('yyyy-MM-dd').format(DateTime.now());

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

  void _selectDate(DateTime dt) {
    setState(() {
      _selectedDay = DateFormat('yyyy-MM-dd').format(dt);
      _visibleMonth = DateTime(dt.year, dt.month, 1);
    });
  }

  Future<void> _exportHealth(String fmt) async {
    final content = fmt == 'csv'
        ? WatchStorage.exportHealthCsv(widget.state.healthDays)
        : const JsonEncoder.withIndent('  ').convert(widget.state.healthDays);
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Health Data ($fmt)',
      fileName: 'qwatch_health.$fmt',
    );
    if (path != null) {
      await File(path).writeAsString(content);
      _snack('Exported health data to $path');
    }
  }

  Future<void> _logDayDialog() async {
    final cur = await widget.state.storage.getDayHealth(_selectedDay);
    final stepsCtrl = TextEditingController(text: '${cur['steps']}');
    final calCtrl = TextEditingController(text: '${cur['calories']}');
    final distCtrl = TextEditingController(text: '${cur['distance_m']}');
    final hrCtrl = TextEditingController(text: '${cur['avg_hr']}');
    final spo2Ctrl = TextEditingController(text: '${cur['spo2']}');
    final stressCtrl = TextEditingController(text: '${cur['stress']}');
    final sleepCtrl = TextEditingController(text: '${cur['sleep_min']}');

    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Log Stats • $_selectedDay'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: stepsCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Steps')),
              const SizedBox(height: 10),
              TextField(controller: calCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Calories (kcal)')),
              const SizedBox(height: 10),
              TextField(controller: distCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Distance (meters)')),
              const SizedBox(height: 10),
              TextField(controller: hrCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Avg Heart Rate (BPM)')),
              const SizedBox(height: 10),
              TextField(controller: spo2Ctrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'SpO2 (%)')),
              const SizedBox(height: 10),
              TextField(controller: stressCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Stress (1–100)')),
              const SizedBox(height: 10),
              TextField(controller: sleepCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total Sleep (minutes)')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) {
      final sleepTotal = int.tryParse(sleepCtrl.text) ?? (cur['sleep_min'] as int);
      cur['steps'] = int.tryParse(stepsCtrl.text) ?? cur['steps'];
      cur['calories'] = double.tryParse(calCtrl.text) ?? cur['calories'];
      cur['distance_m'] = int.tryParse(distCtrl.text) ?? cur['distance_m'];
      cur['avg_hr'] = int.tryParse(hrCtrl.text) ?? cur['avg_hr'];
      cur['spo2'] = int.tryParse(spo2Ctrl.text) ?? cur['spo2'];
      cur['stress'] = int.tryParse(stressCtrl.text) ?? cur['stress'];
      cur['sleep_min'] = sleepTotal;
      if (sleepTotal > 0 && (cur['deep_min'] as int) == 0) {
        cur['deep_min'] = (sleepTotal * 0.24).round();
        cur['rem_min'] = (sleepTotal * 0.22).round();
        cur['light_min'] = (sleepTotal * 0.48).round();
        cur['awake_min'] = (sleepTotal * 0.06).round();
      }
      await widget.state.storage.upsertDailyHealth(cur);
      await widget.state.refreshLocalData();
      _snack('Saved stats for $_selectedDay');
    }
  }

  Future<void> _setStepGoalDialog() async {
    final ctrl = TextEditingController(text: '10000');
    final goal = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Daily Step Goal'),
        content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Steps')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)), child: const Text('Save & Push')),
        ],
      ),
    );
    if (goal != null && goal >= 1000) {
      if (widget.state.ble.connected) {
        await widget.state.ble.setStepGoal(goal);
      }
      final cur = await widget.state.storage.getDayHealth(_selectedDay);
      cur['step_goal'] = goal;
      await widget.state.storage.upsertDailyHealth(cur);
      await widget.state.refreshLocalData();
      _snack('Step goal updated to $goal');
    }
  }

  Map<String, dynamic> _emptyDay(String key) => {
        'day': key,
        'steps': 0,
        'step_goal': 10000,
        'calories': 0.0,
        'distance_m': 0,
        'avg_hr': 0,
        'spo2': 0,
        'stress': 0,
        'sleep_min': 0,
        'deep_min': 0,
        'light_min': 0,
        'rem_min': 0,
        'awake_min': 0,
      };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dayMap = {for (final d in widget.state.healthDays) d['day'].toString(): d};
    final todayKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final selectedDt = DateTime.tryParse(_selectedDay) ?? DateTime.now();
    final day = dayMap[_selectedDay] ?? _emptyDay(_selectedDay);
    final goal = (day['step_goal'] as num?)?.toInt() ?? 10000;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 112),
      children: [
        // Top Action Bar (Wrap-safe for narrow Android screens)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: widget.state.syncing || !widget.state.ble.connected ? null : widget.state.syncHealthFromWatch,
                  icon: widget.state.syncing
                      ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: cs.onPrimary))
                      : const Icon(Icons.sync_rounded, size: 18),
                  label: Text(widget.state.syncing ? 'Syncing…' : 'Sync'),
                ),
                FilledButton.tonalIcon(
                  onPressed: _logDayDialog,
                  icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                  label: const Text('Log Day'),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton.filledTonal(
                  tooltip: 'Set Daily Goal ($goal)',
                  onPressed: _setStepGoalDialog,
                  icon: const Icon(Icons.flag_rounded, size: 19),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  tooltip: 'Export health data',
                  icon: const Icon(Icons.download_rounded),
                  onSelected: _exportHealth,
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'csv', child: Text('Export CSV')),
                    PopupMenuItem(value: 'json', child: Text('Export JSON')),
                  ],
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Interactive 7-Day Week Strip (compact, full width)
        _buildWeekStrip(context, selectedDt, dayMap, todayKey),
        const SizedBox(height: 16),

        // Main Content + Compact Sidebar Calendar
        LayoutBuilder(
          builder: (context, c) {
            final mainDashboard = _buildMainDashboard(context, day, selectedDt, dayMap, todayKey);
            final compactCalendar = _buildCompactCalendar(context, dayMap, todayKey);
            if (c.maxWidth >= 960) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: mainDashboard),
                  const SizedBox(width: 18),
                  SizedBox(width: 344, child: compactCalendar),
                ],
              );
            }
            return Column(
              children: [
                mainDashboard,
                const SizedBox(height: 16),
                compactCalendar,
              ],
            );
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Interactive 7-Day Week Strip
  // ---------------------------------------------------------------------------

  Widget _buildWeekStrip(
    BuildContext context,
    DateTime selectedDt,
    Map<String, Map<String, dynamic>> dayMap,
    String todayKey,
  ) {
    final cs = Theme.of(context).colorScheme;
    final weekStart = selectedDt.subtract(Duration(days: selectedDt.weekday % 7));
    final days = List.generate(7, (i) => weekStart.add(Duration(days: i)));

    return ExpressiveBentoCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      radius: 24,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous week',
            onPressed: () => _selectDate(selectedDt.subtract(const Duration(days: 7))),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
            icon: const Icon(Icons.chevron_left_rounded, size: 20),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, stripC) {
                final ringSz = stripC.maxWidth < 300 ? 27.0 : 34.0;
                return Row(
                  children: days.map((dt) {
                    final key = DateFormat('yyyy-MM-dd').format(dt);
                    final rec = dayMap[key];
                    final steps = (rec?['steps'] as num?)?.toInt() ?? 0;
                    final goal = (rec?['step_goal'] as num?)?.toInt() ?? 10000;
                    final pct = (steps / (goal > 0 ? goal : 10000)).clamp(0.0, 1.0);
                    final selected = key == _selectedDay;
                    final isToday = key == todayKey;

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: Material(
                          color: selected ? cs.primaryContainer : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _selectDate(dt),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 7),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    DateFormat('E').format(dt).substring(0, stripC.maxWidth < 300 ? 1 : 3).toUpperCase(),
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  SizedBox(
                                    width: ringSz,
                                    height: ringSz,
                                    child: CustomPaint(
                                      painter: _DayRingPainter(
                                        progress: pct,
                                        trackColor: cs.outlineVariant.withValues(alpha: selected ? 0.55 : 0.35),
                                        progressColor: selected ? cs.primary : cs.primary.withValues(alpha: 0.85),
                                        strokeWidth: stripC.maxWidth < 300 ? 2.6 : 3.2,
                                      ),
                                      child: Center(
                                        child: Text(
                                          '${dt.day}',
                                          style: TextStyle(
                                            fontSize: stripC.maxWidth < 300 ? 11 : 12.5,
                                            fontWeight: selected || isToday ? FontWeight.w900 : FontWeight.w700,
                                            color: selected ? cs.onPrimaryContainer : cs.onSurface,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
          IconButton(
            tooltip: 'Next week',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
            onPressed: () => _selectDate(selectedDt.add(const Duration(days: 7))),
            icon: const Icon(Icons.chevron_right_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Main Dashboard: Hero Activity Card + 7-Day Bar Chart + Vitals + Sleep
  // ---------------------------------------------------------------------------

  Widget _buildMainDashboard(
    BuildContext context,
    Map<String, dynamic> day,
    DateTime selectedDt,
    Map<String, Map<String, dynamic>> dayMap,
    String todayKey,
  ) {
    final cs = Theme.of(context).colorScheme;
    final dayTitle = DateFormat('EEEE, MMM d').format(selectedDt);
    final isToday = _selectedDay == todayKey;

    final steps = (day['steps'] as num?)?.toInt() ?? 0;
    final goal = (day['step_goal'] as num?)?.toInt() ?? 10000;
    final cal = (day['calories'] as num?)?.toDouble() ?? 0.0;
    final distM = (day['distance_m'] as num?)?.toInt() ?? 0;
    final hr = (day['avg_hr'] as num?)?.toInt() ?? 0;
    final spo2 = (day['spo2'] as num?)?.toInt() ?? 0;
    final stress = (day['stress'] as num?)?.toInt() ?? 0;
    final sleepMin = (day['sleep_min'] as num?)?.toInt() ?? 0;

    final stepsPct = (steps / (goal > 0 ? goal : 10000)).clamp(0.0, 1.0);
    final calPct = (cal / 600.0).clamp(0.0, 1.0);
    final distPct = (distM / 8000.0).clamp(0.0, 1.0);

    // 7-day bar chart data for the selected week
    final weekStart = selectedDt.subtract(Duration(days: selectedDt.weekday % 7));
    final weekDays = List.generate(7, (i) => weekStart.add(Duration(days: i)));
    final maxSteps = math.max(
      goal,
      weekDays.fold<int>(0, (m, dt) {
        final st = (dayMap[DateFormat('yyyy-MM-dd').format(dt)]?['steps'] as num?)?.toInt() ?? 0;
        return st > m ? st : m;
      }),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Hero Activity Progress Card
        ExpressiveBentoCard(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      dayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (isToday) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(999)),
                      child: Text('TODAY', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: cs.onPrimaryContainer)),
                    ),
                  ],
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: 'Edit this day',
                    onPressed: _logDayDialog,
                    icon: const Icon(Icons.edit_rounded, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 26,
                runSpacing: 18,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ExpressiveConcentricRings(
                    stepsPct: stepsPct,
                    calPct: calPct,
                    distPct: distPct,
                    size: 146,
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${(stepsPct * 100).round()}%', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                        Text('$steps steps', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 230, maxWidth: 420),
                    child: Column(
                      children: [
                        _goalBar(cs.primary, 'Steps', '$steps / $goal', stepsPct),
                        const SizedBox(height: 12),
                        _goalBar(const Color(0xFFFF6B35), 'Calories', '${cal.round()} / 600 kcal', calPct),
                        const SizedBox(height: 12),
                        _goalBar(const Color(0xFF2EE8A5), 'Distance', '${(distM / 1000).toStringAsFixed(2)} / 8.0 km', distPct),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 7-Day Steps Bar Chart
        ExpressiveBentoCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Weekly Steps', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text('Goal $goal / day', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant)),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 112,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: weekDays.map((dt) {
                    final key = DateFormat('yyyy-MM-dd').format(dt);
                    final st = (dayMap[key]?['steps'] as num?)?.toInt() ?? 0;
                    final frac = maxSteps > 0 ? (st / maxSteps).clamp(0.0, 1.0) : 0.0;
                    final sel = key == _selectedDay;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => _selectDate(dt),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              st > 0 ? (st >= 1000 ? '${(st / 1000).toStringAsFixed(1)}k' : '$st') : '',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: sel ? cs.primary : cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 4),
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              width: 24,
                              height: math.max(8, frac * 72),
                              decoration: BoxDecoration(
                                color: sel
                                    ? cs.primary
                                    : (st > 0 ? cs.primaryContainer : cs.surfaceContainerHighest),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              DateFormat('E').format(dt),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                                color: sel ? cs.onSurface : cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Vitals Trio + Sleep
        Row(
          children: [
            Expanded(child: _compactVital(cs, Icons.favorite_rounded, const Color(0xFFF43F5E), 'Heart Rate', hr > 0 ? '$hr BPM' : '--')),
            const SizedBox(width: 12),
            Expanded(child: _compactVital(cs, Icons.bloodtype_rounded, const Color(0xFF38BDF8), 'SpO2', spo2 > 0 ? '$spo2%' : '--')),
            const SizedBox(width: 12),
            Expanded(child: _compactVital(cs, Icons.psychology_rounded, cs.primary, 'Stress', stress > 0 ? '$stress / 100' : '--')),
          ],
        ),
        const SizedBox(height: 14),

        ExpressiveBentoCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ExpressiveIconBadge(
                    icon: Icons.bedtime_rounded,
                    size: 38,
                    backgroundColor: cs.primaryContainer,
                    foregroundColor: cs.onPrimaryContainer,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(child: Text('Sleep', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
                  Text(
                    sleepMin > 0 ? '${sleepMin ~/ 60}h ${sleepMin % 60}m' : 'No data',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: sleepMin > 0 ? 18 : 13,
                      color: sleepMin > 0 ? cs.onSurface : cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (sleepMin > 0) ...[
                const SizedBox(height: 14),
                ExpressiveSleepStageBar(
                  deepMin: (day['deep_min'] as num?)?.toInt() ?? 0,
                  remMin: (day['rem_min'] as num?)?.toInt() ?? 0,
                  lightMin: (day['light_min'] as num?)?.toInt() ?? 0,
                  awakeMin: (day['awake_min'] as num?)?.toInt() ?? 0,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Compact Monthly Calendar Sidebar (fixed 344px width, tight 38px day cells)
  // ---------------------------------------------------------------------------

  Widget _buildCompactCalendar(
    BuildContext context,
    Map<String, Map<String, dynamic>> dayMap,
    String todayKey,
  ) {
    final cs = Theme.of(context).colorScheme;
    final firstDay = DateTime(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth = DateTime(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7;
    final monthLabel = DateFormat('MMMM yyyy').format(firstDay);

    int activeDays = 0;
    int totalSteps = 0;
    for (int d = 1; d <= daysInMonth; d++) {
      final key = DateFormat('yyyy-MM-dd').format(DateTime(_visibleMonth.year, _visibleMonth.month, d));
      final st = (dayMap[key]?['steps'] as num?)?.toInt() ?? 0;
      if (st > 0) {
        activeDays++;
        totalSteps += st;
      }
    }
    final avgSteps = activeDays > 0 ? totalSteps ~/ activeDays : 0;

    return ExpressiveBentoCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(monthLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
                onPressed: () => setState(() => _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month - 1, 1)),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
                onPressed: () => setState(() => _visibleMonth = DateTime(_visibleMonth.year, _visibleMonth.month + 1, 1)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                .map((d) => Expanded(
                      child: Center(
                        child: Text(d, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: cs.onSurfaceVariant)),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: 1.0,
            ),
            itemCount: leadingBlanks + daysInMonth,
            itemBuilder: (context, idx) {
              if (idx < leadingBlanks) return const SizedBox.shrink();
              final dayNum = idx - leadingBlanks + 1;
              final dt = DateTime(_visibleMonth.year, _visibleMonth.month, dayNum);
              final key = DateFormat('yyyy-MM-dd').format(dt);
              final rec = dayMap[key];
              final steps = (rec?['steps'] as num?)?.toInt() ?? 0;
              final goal = (rec?['step_goal'] as num?)?.toInt() ?? 10000;
              final pct = (steps / (goal > 0 ? goal : 10000)).clamp(0.0, 1.0);
              final selected = key == _selectedDay;
              final isToday = key == todayKey;

              return Material(
                color: selected
                    ? cs.primaryContainer
                    : (isToday ? cs.surfaceContainerHighest : Colors.transparent),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _selectDate(dt),
                  child: Center(
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: CustomPaint(
                        painter: _DayRingPainter(
                          progress: pct,
                          trackColor: cs.outlineVariant.withValues(alpha: selected ? 0.5 : 0.25),
                          progressColor: cs.primary,
                          strokeWidth: 2.8,
                        ),
                        child: Center(
                          child: Text(
                            '$dayNum',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: selected || isToday ? FontWeight.w900 : FontWeight.w600,
                              color: selected ? cs.onPrimaryContainer : cs.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Active: $activeDays d', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
              Text('Avg: $avgSteps steps', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _selectDate(DateTime.now()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Text('Today', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: cs.primary)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _goalBar(Color color, String label, String value, double pct) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
        const SizedBox(height: 5),
        LinearProgressIndicator(value: pct, minHeight: 8, color: color),
      ],
    );
  }

  Widget _compactVital(ColorScheme cs, IconData icon, Color accent, String label, String val) {
    return ExpressiveBentoCard(
      padding: const EdgeInsets.all(15),
      radius: 22,
      child: Row(
        children: [
          ExpressiveIconBadge(icon: icon, size: 38, backgroundColor: accent.withValues(alpha: 0.16), foregroundColor: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(val, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                Text(label, style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DayRingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color progressColor;
  final double strokeWidth;

  _DayRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
    this.strokeWidth = 3.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -math.pi / 2,
        math.pi * 2 * progress.clamp(0.02, 1.0),
        false,
        Paint()
          ..color = progressColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DayRingPainter old) =>
      old.progress != progress || old.progressColor != progressColor || old.trackColor != trackColor;
}
