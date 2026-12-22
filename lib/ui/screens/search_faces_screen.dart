import 'package:flutter/material.dart';

import '../../core/app_state.dart';
import '../widgets/expressive.dart';
import '../widgets/watch_frame.dart';

/// Dedicated full-page Watch Face Search & Filter screen opened from the
/// detached right-side Search FAB.
class SearchFacesScreen extends StatefulWidget {
  final AppState state;
  final VoidCallback onEditFace;

  const SearchFacesScreen({
    super.key,
    required this.state,
    required this.onEditFace,
  });

  @override
  State<SearchFacesScreen> createState() => _SearchFacesScreenState();
}

class _SearchFacesScreenState extends State<SearchFacesScreen> {
  late final TextEditingController _ctrl;
  final FocusNode _focus = FocusNode();
  bool _busy = false;
  String? _installingKey;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.state.gallerySearch);
    widget.state.addListener(_onUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    widget.state.removeListener(_onUpdate);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onUpdate() {
    if (mounted) setState(() {});
  }

  void _snack(String msg, {bool error = false}) {
    if (!mounted) return;
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? cs.errorContainer : null,
      ),
    );
  }

  Future<void> _installSpec(Map<String, dynamic> spec) async {
    if (!widget.state.ble.connected) {
      _snack('Connect your QCY watch first.', error: true);
      return;
    }

    final key = spec['id']?.toString() ?? spec['name']?.toString() ?? '';
    setState(() {
      _busy = true;
      _installingKey = key;
    });
    try {
      await widget.state.installSpecToWatch(spec);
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final all = widget.state.currentTemplates;
    final search = widget.state.gallerySearch;
    final brandFilter = widget.state.galleryBrandFilter;

    final brands = <String>{'All', 'Analog', 'Digital'};
    for (final t in all) {
      final b = (t['brand']?.toString() ?? '').trim();
      if (b.isNotEmpty) brands.add(b);
    }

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

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 4,
        title: TextField(
          controller: _ctrl,
          focusNode: _focus,
          textInputAction: TextInputAction.search,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          decoration: const InputDecoration(
            hintText: 'Search watch faces...',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
            isDense: true,
            contentPadding: EdgeInsets.symmetric(vertical: 10),
          ),
          onChanged: widget.state.setGallerySearch,
        ),
        actions: [
          if (search.isNotEmpty)
            IconButton(
              tooltip: 'Clear',
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                _ctrl.clear();
                widget.state.setGallerySearch('');
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: ExpressiveDropdown<String>(
              iconOnly: true,
              showActiveBadge: brandFilter != 'All',
              icon: Icons.filter_list_rounded,
              value: brands.contains(brandFilter) ? brandFilter : 'All',
              items: brands.map((b) => (b, b)).toList(),
              onChanged: widget.state.setGalleryBrandFilter,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Quick Brand / Type Filter Strip
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              itemCount: brands.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final b = brands.elementAt(i);
                final selected = brandFilter == b;
                return ChoiceChip(
                  label: Text(
                    b,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) => widget.state.setGalleryBrandFilter(b),
                );
              },
            ),
          ),

          // Results Grid
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search_off_rounded, size: 48, color: cs.onSurfaceVariant.withValues(alpha: 0.6)),
                          const SizedBox(height: 12),
                          const Text('No matching watch faces', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          Text(
                            'Try another keyword or clear your brand filter.',
                            style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                          ),
                          if (search.isNotEmpty || brandFilter != 'All') ...[
                            const SizedBox(height: 14),
                            FilledButton.tonal(
                              onPressed: () {
                                _ctrl.clear();
                                widget.state.setGallerySearch('');
                                widget.state.setGalleryBrandFilter('All');
                              },
                              child: const Text('Reset filters'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 500;
                      final cols = (constraints.maxWidth / 228).floor().clamp(2, 6);
                      return GridView.builder(
                        padding: EdgeInsets.fromLTRB(narrow ? 12 : 20, 8, narrow ? 12 : 20, 28),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          mainAxisSpacing: narrow ? 10 : 16,
                          crossAxisSpacing: narrow ? 10 : 16,
                          mainAxisExtent: narrow ? 268 : 300,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, idx) {
                          final tpl = filtered[idx];
                          final isAnalog =
                              ((tpl['layers'] as List?) ?? const []).any((l) => (l as Map)['kind'] == 'analog_hands');
                          final tplKey = tpl['id']?.toString() ?? tpl['name']?.toString() ?? '';

                          return ExpressiveBentoCard(
                            padding: EdgeInsets.all(narrow ? 10 : 14),
                            radius: narrow ? 22 : 28,
                            onTap: () {
                              widget.state.loadTemplateIntoEditor(tpl);
                              widget.onEditFace();
                              Navigator.of(context).pop();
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
                                if (_busy && _installingKey == tplKey)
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
                                      widget.onEditFace();
                                      Navigator.of(context).pop();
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
      ),
    );
  }
}
