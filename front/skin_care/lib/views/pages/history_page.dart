import 'package:flutter/material.dart';

import '../../data/notifiers.dart';
import '../../data/scan_repository.dart';
import '../../models/scan_record.dart';
import '../../modules/formatters.dart';
import '../widgets/ui_kit.dart';
import 'scan_detail_page.dart';
import 'settings_page.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final ScanRepository _repository = ScanRepository.instance;
  final TextEditingController _search = TextEditingController();

  List<ScanRecord> _scans = const [];
  ScanStats _stats = ScanStats.empty;
  bool _loading = true;
  String? _tier;
  bool _uncertainOnly = false;

  @override
  void initState() {
    super.initState();
    scanRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    scanRevision.removeListener(_load);
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final scans = await _repository.listScans(
        query: _search.text,
        tier: _tier,
        uncertainOnly: _uncertainOnly,
      );
      final stats = await _repository.stats();
      if (!mounted) return;
      setState(() {
        _scans = scans;
        _stats = stats;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _delete(ScanRecord scan) async {
    if (scan.id == null) return;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this scan?',
      message: 'The scan, its images and its chat will be removed from this '
          'device. This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!confirmed) return;

    await _repository.deleteScan(scan.id!);
    if (activeScan.value?.id == scan.id) {
      activeScan.value = null;
    }
    scanRevision.value++;
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text('Your skin over time', style: textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              'Every scan is saved on this device. Use the trend to see if '
              'your skin is improving.',
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.65),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            _TrendCard(stats: _stats, scans: _scans),
            const SizedBox(height: 16),
            TextField(
              controller: _search,
              onChanged: (_) => _load(),
              decoration: InputDecoration(
                hintText: 'Search conditions or advice',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          _load();
                        },
                      ),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _FilterChip(
                    label: 'All',
                    selected: _tier == null && !_uncertainOnly,
                    onSelected: () {
                      setState(() {
                        _tier = null;
                        _uncertainOnly = false;
                      });
                      _load();
                    },
                  ),
                  const SizedBox(width: 8),
                  for (final tier in ['low', 'moderate', 'high']) ...[
                    _FilterChip(
                      label: tierLabel(tier),
                      selected: _tier == tier,
                      onSelected: () {
                        setState(
                          () => _tier = _tier == tier ? null : tier,
                        );
                        _load();
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  _FilterChip(
                    label: 'Low confidence',
                    selected: _uncertainOnly,
                    onSelected: () {
                      setState(() => _uncertainOnly = !_uncertainOnly);
                      _load();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_scans.isEmpty)
              EmptyState(
                icon: Icons.history_rounded,
                title: _search.text.isEmpty ? 'No scans yet' : 'No matches',
                message: _search.text.isEmpty
                    ? 'Scan your skin to start your history and trend.'
                    : 'Try another search word or filter.',
                action: _search.text.isEmpty
                    ? FilledButton(
                        onPressed: () => selectedTab.value = 0,
                        child: const Text('Start a scan'),
                      )
                    : null,
              )
            else
              ..._buildTimeline(),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTimeline() {
    final widgets = <Widget>[];
    String? previousGroup;

    for (final scan in _scans) {
      final group = relativeDay(scan.createdAt);
      if (group != previousGroup) {
        widgets.add(
          Padding(
            padding: EdgeInsets.only(
              top: previousGroup == null ? 0 : 18,
              bottom: 8,
            ),
            child: Text(
              group,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.55),
                    letterSpacing: 0.6,
                  ),
            ),
          ),
        );
        previousGroup = group;
      }
      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _ScanTile(
            scan: scan,
            onTap: () async {
              if (scan.id == null) return;
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ScanDetailPage(scanId: scan.id!),
                ),
              );
              if (mounted) _load();
            },
            onDelete: () => _delete(scan),
          ),
        ),
      );
    }
    return widgets;
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}

class _TrendCard extends StatelessWidget {
  final ScanStats stats;
  final List<ScanRecord> scans;

  const _TrendCard({required this.stats, required this.scans});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final delta = stats.delta;
    final deltaColor = delta == null
        ? scheme.onSurface
        : delta > 0
            ? const Color(0xFFDC2626)
            : const Color(0xFF0F766E);

    return SectionCard(
      title: 'Trend summary',
      icon: Icons.insights_outlined,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: StatTile(
                  value: '${stats.total}',
                  label: 'Scans',
                ),
              ),
              Expanded(
                child: StatTile(
                  value: stats.total == 0
                      ? '--'
                      : stats.average.round().toString(),
                  label: 'Average severity',
                ),
              ),
              Expanded(
                child: StatTile(
                  value: delta == null
                      ? '--'
                      : '${delta > 0 ? '+' : ''}${delta.round()}',
                  label: 'Since last scan',
                  valueColor: deltaColor,
                ),
              ),
            ],
          ),
          if (scans.isNotEmpty) ...[
            const SizedBox(height: 16),
            _TrendBars(scans: scans),
          ],
          if (stats.uncertainCount > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.blur_on_rounded,
                  size: 16,
                  color: scheme.onSurface.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${stats.uncertainCount} scan'
                    '${stats.uncertainCount == 1 ? '' : 's'} had low '
                    'confidence.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurface.withValues(alpha: 0.6),
                        ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TrendBars extends StatelessWidget {
  final List<ScanRecord> scans;

  const _TrendBars({required this.scans});

  @override
  Widget build(BuildContext context) {
    final recent = scans.take(7).toList().reversed.toList();

    return SizedBox(
      height: 58,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final scan in recent)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Container(
                  height: 8 + (scan.severity.clamp(0, 100) / 100) * 46,
                  decoration: BoxDecoration(
                    color: tierColor(scan.tier).withValues(alpha: 0.85),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(6),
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

class _ScanTile extends StatelessWidget {
  final ScanRecord scan;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _ScanTile({
    required this.scan,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final color = tierColor(scan.tier);

    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  scan.severity.round().toString(),
                  style: textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      scan.conditionLabel,
                      style: textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${scan.tierLabel} severity. '
                      '${formatTime(scan.createdAt)}'
                      '${scan.isUncertain ? ' - low confidence' : ''}',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurface.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Scan options',
                icon: Icon(
                  Icons.more_vert_rounded,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
                onSelected: (value) {
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete scan'),
                  ),
                ],
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurface.withValues(alpha: 0.4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
