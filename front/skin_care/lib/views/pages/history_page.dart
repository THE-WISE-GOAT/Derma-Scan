// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/notifiers.dart';
import '../../data/scan_repository.dart';
import '../../models/daily_log.dart';
import '../../models/scan_record.dart';
import '../../modules/formatters.dart';
import '../widgets/ui_kit.dart';
import 'scan_detail_page.dart';

class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final ScanRepository _repository = ScanRepository.instance;
  final TextEditingController _search = TextEditingController();

  List<ScanRecord> _scans = const [];
  List<ScanRecord> _allScans = const [];
  Map<String, DailyLog> _logs = const {};
  ScanStats _stats = ScanStats.empty;
  bool _loading = true;
  bool _calendar = false;
  String? _tier;
  bool _uncertainOnly = false;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedDay =
      DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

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
      final all = await _repository.listScans();
      final stats = await _repository.stats();
      final logs = await _repository.loadDailyLogs();
      if (!mounted) return;
      setState(() {
        _scans = scans;
        _allScans = all;
        _stats = stats;
        _logs = logs;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _openScan(ScanRecord scan) async {
    if (scan.id == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ScanDetailPage(scanId: scan.id!)),
    );
    if (mounted) _load();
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
  }

  Future<void> _editDayNote(DateTime day) async {
    final key = dateKey(day);
    final existing = _logs[key];
    final controller = TextEditingController(text: existing?.note ?? '');
    final note = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Note for ${formatDate(day)}'),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Products, symptoms, changes...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (note == null || !mounted) return;

    await _repository.saveDailyLog(
      day: day,
      note: note,
      feeling: existing?.feeling ?? 0,
    );
    await _load();
  }

  List<ScanRecord> get _dayScans => _allScans
      .where((scan) => dateKey(scan.createdAt) == dateKey(_selectedDay))
      .toList();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('History & calendar')),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ContentWidth(
            maxWidth: 1000,
            child: _loading
                ? const SizedBox(
                    height: 420,
                    child: Center(child: CircularProgressIndicator()),
                  )
                : ListView(
                    children: [
                      Text('Your skin over time', style: textTheme.headlineSmall),
                      const SizedBox(height: 6),
                      Text(
                        'Every scan is saved on this device. Use the trend, '
                        'calendar and notes to follow your skin.',
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.view_list_outlined, size: 18),
                            label: Text('List'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.calendar_month_outlined, size: 18),
                            label: Text('Calendar'),
                          ),
                        ],
                        selected: {_calendar},
                        onSelectionChanged: (values) =>
                            setState(() => _calendar = values.first),
                      ),
                      const SizedBox(height: 16),
                      if (_calendar)
                        _buildCalendar()
                      else
                        _buildList(),
                      const SizedBox(height: 24),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TrendCard(stats: _stats, scans: _allScans),
        const SizedBox(height: 16),
        TextField(
          controller: _search,
          onChanged: (_) => _load(),
          decoration: InputDecoration(
            hintText: 'Search conditions, notes or advice',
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
        const SizedBox(height: 10),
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
              _FilterChip(
                label: 'High',
                selected: _tier == 'high',
                onSelected: () {
                  setState(() {
                    _tier = _tier == 'high' ? null : 'high';
                    _uncertainOnly = false;
                  });
                  _load();
                },
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Moderate',
                selected: _tier == 'moderate',
                onSelected: () {
                  setState(() {
                    _tier = _tier == 'moderate' ? null : 'moderate';
                    _uncertainOnly = false;
                  });
                  _load();
                },
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Low',
                selected: _tier == 'low',
                onSelected: () {
                  setState(() {
                    _tier = _tier == 'low' ? null : 'low';
                    _uncertainOnly = false;
                  });
                  _load();
                },
              ),
              const SizedBox(width: 8),
              _FilterChip(
                label: 'Low confidence',
                selected: _uncertainOnly,
                onSelected: () {
                  setState(() {
                    _uncertainOnly = !_uncertainOnly;
                    _tier = null;
                  });
                  _load();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_scans.isEmpty)
          EmptyState(
            icon: Icons.history_rounded,
            title: _search.text.isEmpty ? 'No scans yet' : 'No matches',
            message: _search.text.isEmpty
                ? 'Scan your skin to start your history and trend.'
                : 'Try another search word or filter.',
            action: _search.text.isEmpty
                ? FilledButton(
                    onPressed: () => selectedTab.value = 1,
                    child: const Text('Start a scan'),
                  )
                : null,
          )
        else
          ..._buildTimeline(),
      ],
    );
  }

  Widget _buildCalendar() {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final scanDays = _allScans.map((scan) => dateKey(scan.createdAt)).toSet();
    final logDays = _logs.keys.toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: '${monthNames[_month.month - 1]} ${_month.year}',
          icon: Icons.calendar_month_rounded,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => setState(() {
                  _month = DateTime(_month.year, _month.month - 1);
                }),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: () => setState(() {
                  _month = DateTime(_month.year, _month.month + 1);
                }),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  for (final day in weekdayShort)
                    Expanded(
                      child: Center(
                        child: Text(
                          day,
                          style: textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              _MonthGrid(
                month: _month,
                selectedDay: _selectedDay,
                scanDays: scanDays,
                logDays: logDays,
                onSelect: (day) => setState(() => _selectedDay = day),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _LegendDot(color: scheme.primary, label: 'Scan'),
                  _LegendDot(
                    color: scheme.secondary,
                    label: 'Check-in note',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _DayDetails(
          day: _selectedDay,
          scans: _dayScans,
          log: _logs[dateKey(_selectedDay)],
          onEditNote: () => _editDayNote(_selectedDay),
          onOpenScan: _openScan,
        ),
      ],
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
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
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
            onTap: () => _openScan(scan),
            onDelete: () => _delete(scan),
          ),
        ),
      );
    }
    return widgets;
  }
}

class _MonthGrid extends StatelessWidget {
  final DateTime month;
  final DateTime selectedDay;
  final Set<String> scanDays;
  final Set<String> logDays;
  final ValueChanged<DateTime> onSelect;

  const _MonthGrid({
    required this.month,
    required this.selectedDay,
    required this.scanDays,
    required this.logDays,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final firstWeekday = (DateTime(month.year, month.month, 1).weekday + 6) % 7;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final totalCells = firstWeekday + daysInMonth;
    final rows = (totalCells / 7).ceil();
    final cells = rows * 7;

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: cells,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: 1,
      ),
      itemBuilder: (context, index) {
        final dayNumber = index - firstWeekday + 1;
        if (dayNumber < 1 || dayNumber > daysInMonth) {
          return const SizedBox.shrink();
        }
        final day = DateTime(month.year, month.month, dayNumber);
        final key = dateKey(day);
        final isSelected = dateKey(selectedDay) == key;
        final isToday = dateKey(DateTime.now()) == key;
        final hasScan = scanDays.contains(key);
        final hasLog = logDays.contains(key);

        return Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            color: isSelected
                ? scheme.primary
                : (isToday
                    ? scheme.primaryContainer.withValues(alpha: 0.7)
                    : Colors.transparent),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: isToday && !isSelected
                    ? scheme.primary
                    : Colors.transparent,
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => onSelect(day),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$dayNumber',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: isSelected
                              ? scheme.onPrimary
                              : scheme.onSurface,
                          fontWeight:
                              isToday ? FontWeight.w800 : FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (hasScan)
                        _TinyDot(
                          color: isSelected
                              ? scheme.onPrimary
                              : scheme.primary,
                        ),
                      if (hasLog) ...[
                        if (hasScan) const SizedBox(width: 3),
                        _TinyDot(
                          color: isSelected
                              ? scheme.onPrimary
                              : scheme.secondary,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TinyDot extends StatelessWidget {
  final Color color;

  const _TinyDot({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 5,
      height: 5,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _DayDetails extends StatelessWidget {
  final DateTime day;
  final List<ScanRecord> scans;
  final DailyLog? log;
  final VoidCallback onEditNote;
  final ValueChanged<ScanRecord> onOpenScan;

  const _DayDetails({
    required this.day,
    required this.scans,
    required this.log,
    required this.onEditNote,
    required this.onOpenScan,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final note = log;

    return SectionCard(
      title: relativeDay(day),
      icon: Icons.event_note_outlined,
      trailing: IconButton(
        tooltip: note == null ? 'Add note' : 'Edit note',
        onPressed: onEditNote,
        icon: Icon(
          note == null ? Icons.add_comment_outlined : Icons.edit_outlined,
          size: 19,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            formatDate(day),
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (scans.isEmpty)
            Text(
              'No scans on this day.',
              style: textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            )
          else
            for (final scan in scans)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ScanTile(
                  scan: scan,
                  onTap: () => onOpenScan(scan),
                  onDelete: null,
                  compact: true,
                ),
              ),
          if (note != null && note.note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(note.note, style: textTheme.bodyMedium),
            ),
          ],
        ],
      ),
    );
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
            : const Color(0xFF0D9488);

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
            const SizedBox(height: 12),
            SeverityBar(
              score: stats.average,
              tier: stats.average < 30
                  ? 'low'
                  : (stats.average < 60 ? 'moderate' : 'high'),
              showLabels: true,
            ),
          ],
          if (stats.uncertainCount > 0) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.blur_on_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${stats.uncertainCount} scan'
                    '${stats.uncertainCount == 1 ? '' : 's'} had low '
                    'confidence.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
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
  final VoidCallback? onDelete;
  final bool compact;

  const _ScanTile({
    required this.scan,
    required this.onTap,
    required this.onDelete,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final color = tierColorOn(context, scan.tier);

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
                  color: color.withValues(alpha: 0.14),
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
                      compact
                          ? '${scan.tierLabel} severity. '
                              '${formatTime(scan.createdAt)}'
                          : '${scan.tierLabel} severity. '
                              '${formatTime(scan.createdAt)}'
                              '${scan.isUncertain ? ' - low confidence' : ''}',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 8),
                      SeverityBar(
                        score: scan.severity,
                        tier: scan.tier,
                        height: 5,
                      ),
                    ],
                  ],
                ),
              ),
              if (onDelete != null)
                PopupMenuButton<String>(
                  tooltip: 'Scan options',
                  icon: Icon(
                    Icons.more_vert_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  onSelected: (value) {
                    if (value == 'delete') onDelete!();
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
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
