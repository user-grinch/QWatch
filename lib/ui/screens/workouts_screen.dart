import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../../core/protocol.dart';
import '../../core/storage.dart';
import '../widgets/expressive.dart';

/// Modern Material 3 Workouts Hub:
/// Full-width 4-stat summary row, clean category dropdown + sport card grid,
/// and a dedicated Workout History panel with a polished empty state & export sheet.
class WorkoutsScreen extends StatefulWidget {
  final AppState state;

  const WorkoutsScreen({super.key, required this.state});

  @override
  State<WorkoutsScreen> createState() => _WorkoutsScreenState();
}

class _WorkoutsScreenState extends State<WorkoutsScreen> {
  String _category = 'Running';
  int _selectedMode = 0x08; // Outdoor Run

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

  static IconData _iconForCategory(String cat) {
    return switch (cat) {
      'Running' => Icons.directions_run_rounded,
      'Walking' => Icons.directions_walk_rounded,
      'Cycling' => Icons.directions_bike_rounded,
      'Water' => Icons.pool_rounded,
      'Fitness' => Icons.fitness_center_rounded,
      'Cardio' => Icons.local_fire_department_rounded,
      'Mind & Body' => Icons.self_improvement_rounded,
      'Ball Sports' => Icons.sports_soccer_rounded,
      'Combat' => Icons.sports_mma_rounded,
      'Dance' => Icons.music_note_rounded,
      'Winter' => Icons.ac_unit_rounded,
      _ => Icons.terrain_rounded,
    };
  }

  Future<void> _sendWorkoutState(int stateCode, String label) async {
    if (!widget.state.ble.connected) {
      _snack('Connect your watch first to start a live workout.', error: true);
      return;
    }
    try {
      await widget.state.ble.controlWorkout(_selectedMode, stateCode);
      if (stateCode == 1) {
        widget.state.activeWorkoutMode = _selectedMode;
        widget.state.activeWorkoutStart = DateTime.now();
      } else if (stateCode == 4) {
        widget.state.activeWorkoutMode = null;
        widget.state.activeWorkoutStart = null;
      }
      setState(() {});
      _snack('Watch workout: $label');
    } catch (e) {
      _snack('Workout command failed: $e', error: true);
    }
  }

  Future<void> _logManualWorkout() async {
    final durCtrl = TextEditingController(text: '30');
    final distCtrl = TextEditingController(text: '5000');
    final calCtrl = TextEditingController(text: '320');
    final hrCtrl = TextEditingController(text: '142');
    int mode = _selectedMode;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log Workout'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: mode,
                decoration: const InputDecoration(labelText: 'Activity'),
                items: SmaProtocol.sportModes.entries
                    .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value['name']!)))
                    .toList(),
                onChanged: (v) => mode = v ?? mode,
              ),
              const SizedBox(height: 10),
              TextField(controller: durCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (minutes)')),
              const SizedBox(height: 10),
              TextField(controller: distCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Distance (meters)')),
              const SizedBox(height: 10),
              TextField(controller: calCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Calories (kcal)')),
              const SizedBox(height: 10),
              TextField(controller: hrCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Avg Heart Rate (BPM)')),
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
      final info = SmaProtocol.sportModes[mode] ?? {'name': 'Workout', 'category': 'Fitness'};
      await widget.state.storage.insertWorkout({
        'id': 'wk_${DateTime.now().millisecondsSinceEpoch}',
        'start_time': DateTime.now().toIso8601String(),
        'duration_s': (int.tryParse(durCtrl.text) ?? 30) * 60,
        'mode': mode,
        'sport_name': info['name']!,
        'category': info['category']!,
        'steps': 0,
        'distance_m': int.tryParse(distCtrl.text) ?? 0,
        'calories': double.tryParse(calCtrl.text) ?? 0.0,
        'avg_hr': int.tryParse(hrCtrl.text) ?? 0,
        'max_hr': (int.tryParse(hrCtrl.text) ?? 0) + 18,
        'min_hr': 90,
        'cadence_spm': 0,
        'notes': '',
      });
      await widget.state.refreshLocalData();
      _snack('Workout logged');
    }
  }

  Future<void> _exportWorkout(Map<String, dynamic> w, String fmt) async {
    final content = switch (fmt) {
      'gpx' => WatchStorage.exportWorkoutGpx(w),
      'tcx' => WatchStorage.exportWorkoutTcx(w),
      _ => WatchStorage.exportWorkoutCsv(w),
    };
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Workout ($fmt)',
      fileName: 'workout_${w['id']}.$fmt',
    );
    if (path != null) {
      await File(path).writeAsString(content);
      _snack('Exported $fmt to $path');
    }
  }

  void _openWorkoutDetail(Map<String, dynamic> w) {
    final cs = Theme.of(context).colorScheme;
    final cat = w['category']?.toString() ?? 'Fitness';
    final icon = _iconForCategory(cat);
    final durMin = ((w['duration_s'] as num?) ?? 0) ~/ 60;
    final distKm = (((w['distance_m'] as num?) ?? 0) / 1000).toStringAsFixed(2);
    final cal = ((w['calories'] as num?) ?? 0).round();
    final avgHr = (w['avg_hr'] as num?)?.toInt() ?? 0;

    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExpressiveIconBadge(icon: icon, size: 48, backgroundColor: cs.primaryContainer, foregroundColor: cs.onPrimaryContainer),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(w['sport_name']?.toString() ?? 'Workout', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      Text((w['start_time']?.toString() ?? '').substring(0, 16).replaceFirst('T', ' '), style: TextStyle(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                Chip(avatar: const Icon(Icons.timer_rounded, size: 16), label: Text('$durMin min')),
                Chip(avatar: const Icon(Icons.straighten_rounded, size: 16), label: Text('$distKm km')),
                Chip(avatar: const Icon(Icons.local_fire_department_rounded, size: 16), label: Text('$cal kcal')),
                if (avgHr > 0) Chip(avatar: const Icon(Icons.favorite_rounded, size: 16), label: Text('Avg $avgHr BPM')),
              ],
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _exportWorkout(w, 'gpx');
                  },
                  icon: const Icon(Icons.map_rounded, size: 18),
                  label: const Text('Export GPX'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _exportWorkout(w, 'tcx');
                  },
                  icon: const Icon(Icons.code_rounded, size: 18),
                  label: const Text('Export TCX'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _exportWorkout(w, 'csv');
                  },
                  icon: const Icon(Icons.table_view_rounded, size: 18),
                  label: const Text('CSV'),
                ),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await widget.state.storage.deleteWorkout(w['id'].toString());
                    await widget.state.refreshLocalData();
                  },
                  icon: Icon(Icons.delete_outline_rounded, color: cs.error),
                  label: Text('Delete', style: TextStyle(color: cs.error)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workouts = widget.state.workouts;
    final totalMin = workouts.fold<int>(0, (sum, w) => sum + (((w['duration_s'] as num?) ?? 0) ~/ 60));
    final totalKm = workouts.fold<double>(0, (sum, w) => sum + (((w['distance_m'] as num?) ?? 0) / 1000.0));
    final totalKcal = workouts.fold<int>(0, (sum, w) => sum + ((w['calories'] as num?) ?? 0).round());

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 112),
      children: [
        // Full-width responsive summary strip
        LayoutBuilder(
          builder: (context, c) {
            final cards = [
              _summaryCard(context, Icons.emoji_events_rounded, '${workouts.length}', 'Sessions'),
              _summaryCard(context, Icons.route_rounded, '${totalKm.toStringAsFixed(1)} km', 'Distance'),
              _summaryCard(context, Icons.timer_rounded, '$totalMin min', 'Active Time'),
              _summaryCard(context, Icons.local_fire_department_rounded, '$totalKcal', 'Calories'),
            ];
            if (c.maxWidth >= 700) {
              return Row(
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[1]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[2]),
                  const SizedBox(width: 12),
                  Expanded(child: cards[3]),
                ],
              );
            }
            return Column(
              children: [
                Row(children: [Expanded(child: cards[0]), const SizedBox(width: 12), Expanded(child: cards[1])]),
                const SizedBox(height: 12),
                Row(children: [Expanded(child: cards[2]), const SizedBox(width: 12), Expanded(child: cards[3])]),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // Balanced 2-Column Layout: Launcher + History
        LayoutBuilder(
          builder: (context, c) {
            final launcher = _buildLauncherCard(context);
            final history = _buildHistoryCard(context);
            if (c.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: launcher),
                  const SizedBox(width: 18),
                  Expanded(flex: 5, child: history),
                ],
              );
            }
            return Column(
              children: [
                launcher,
                const SizedBox(height: 16),
                history,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildLauncherCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = widget.state.activeWorkoutMode != null;
    final categories = <String>{for (final v in SmaProtocol.sportModes.values) v['category']!}.toList();
    final visibleModes = SmaProtocol.sportModes.entries.where((e) => e.value['category'] == _category).toList();
    final selectedName = SmaProtocol.sportModes[_selectedMode]?['name'] ?? 'Outdoor Run';

    return ExpressiveBentoCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Start a Workout',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Choose a sport to launch on your watch',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              ExpressiveDropdown<String>(
                width: 170,
                icon: _iconForCategory(_category),
                value: _category,
                items: categories.map((cat) => (cat, cat)).toList(),
                itemIconBuilder: _iconForCategory,
                onChanged: (v) {
                  setState(() {
                    _category = v;
                    final first = SmaProtocol.sportModes.entries.firstWhere((e) => e.value['category'] == v);
                    _selectedMode = first.key;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Sport Selection Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 195,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: 54,
            ),
            itemCount: visibleModes.length,
            itemBuilder: (context, idx) {
              final e = visibleModes[idx];
              final sel = _selectedMode == e.key;
              final icon = _iconForCategory(e.value['category']!);
              return Material(
                color: sel ? cs.primaryContainer : cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() => _selectedMode = e.key),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: sel ? Border.all(color: cs.primary, width: 1.8) : null,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Icon(icon, size: 19, color: sel ? cs.onPrimaryContainer : cs.onSurfaceVariant),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            e.value['name']!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: sel ? cs.onPrimaryContainer : cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 18),

          // Primary CTA Row
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: () => _sendWorkoutState(1, 'Started $selectedName'),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text('Start $selectedName', overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 46,
                child: OutlinedButton.icon(
                  onPressed: _logManualWorkout,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Log'),
                ),
              ),
            ],
          ),

          if (active) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _sendWorkoutState(2, 'Paused'),
                    icon: const Icon(Icons.pause_rounded, size: 18),
                    label: const Text('Pause'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _sendWorkoutState(3, 'Resumed'),
                    icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                    label: const Text('Resume'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => _sendWorkoutState(4, 'Stopped'),
                    icon: const Icon(Icons.stop_rounded, size: 18),
                    label: const Text('Stop'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final workouts = widget.state.workouts;

    return ExpressiveBentoCard(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recent Workouts',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      'Tap any workout to view details or export',
                      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(999)),
                child: Text('${workouts.length}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (workouts.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  ExpressiveIconBadge(
                    icon: Icons.directions_run_rounded,
                    size: 54,
                    backgroundColor: cs.primaryContainer,
                    foregroundColor: cs.onPrimaryContainer,
                  ),
                  const SizedBox(height: 14),
                  const Text('No workouts yet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                  const SizedBox(height: 4),
                  Text(
                    'Sync from your watch or log your first session to track distance, calories, and heart rate.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, height: 1.45),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.tonalIcon(
                    onPressed: _logManualWorkout,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Log your first workout'),
                  ),
                ],
              ),
            )
          else
            ExpressiveGroupedList(
              tileColor: cs.surfaceContainerHigh,
              children: workouts.map((w) {
                final cat = w['category']?.toString() ?? 'Fitness';
                final icon = _iconForCategory(cat);
                final durMin = ((w['duration_s'] as num?) ?? 0) ~/ 60;
                final distKm = (((w['distance_m'] as num?) ?? 0) / 1000).toStringAsFixed(2);
                final cal = ((w['calories'] as num?) ?? 0).round();
                return ExpressiveSettingTile(
                  icon: icon,
                  iconBg: cs.primaryContainer,
                  iconFg: cs.onPrimaryContainer,
                  title: w['sport_name']?.toString() ?? 'Workout',
                  subtitle: '${(w['start_time']?.toString() ?? '').substring(0, 16).replaceFirst('T', ' ')}  •  $durMin min  •  $distKm km  •  $cal kcal',
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openWorkoutDetail(w),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _summaryCard(BuildContext context, IconData icon, String val, String label) {
    final cs = Theme.of(context).colorScheme;
    return ExpressiveBentoCard(
      padding: const EdgeInsets.all(16),
      radius: 24,
      child: Row(
        children: [
          ExpressiveIconBadge(
            icon: icon,
            size: 42,
            backgroundColor: cs.primaryContainer,
            foregroundColor: cs.onPrimaryContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(val, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                Text(label, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
