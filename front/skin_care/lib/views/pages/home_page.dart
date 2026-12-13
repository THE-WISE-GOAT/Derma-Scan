// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../data/notifiers.dart';
import '../../data/profile_store.dart';
import '../../data/scan_repository.dart';
import '../../models/daily_log.dart';
import '../../models/scan_record.dart';
import '../../models/user_profile.dart';
import '../../modules/app_theme.dart';
import '../../modules/formatters.dart';
import '../widgets/ui_kit.dart';
import 'scan_detail_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final ScanRepository _repository = ScanRepository.instance;

  ScanStats _stats = ScanStats.empty;
  ScanRecord? _latest;
  DailyLog? _todayLog;
  bool _loading = true;
  bool _savingLog = false;

  @override
  void initState() {
    super.initState();
    ProfileStore.profile.addListener(_onProfileChanged);
    scanRevision.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    ProfileStore.profile.removeListener(_onProfileChanged);
    scanRevision.removeListener(_load);
    super.dispose();
  }

  void _onProfileChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    try {
      final stats = await _repository.stats();
      final latest = await _repository.getLatestScan();
      final log = await _repository.loadDailyLog(DateTime.now());
      if (!mounted) return;
      setState(() {
        _stats = stats;
        _latest = latest;
        _todayLog = log;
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

  Future<void> _saveCheckIn(int feeling, String note) async {
    setState(() => _savingLog = true);
    final log = await _repository.saveDailyLog(
      day: DateTime.now(),
      note: note,
      feeling: feeling,
    );
    if (!mounted) return;
    setState(() {
      _todayLog = log.isEmpty ? null : log;
      _savingLog = false;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            log.isEmpty ? 'Check-in removed.' : 'Today\'s check-in saved.',
          ),
        ),
      );
  }

  Future<void> _editCheckIn() async {
    final feeling = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CheckInSheet(initial: _todayLog),
    );
    if (feeling == null || !mounted) return;
    final note = await _askNote(_todayLog?.note ?? '');
    if (note == null || !mounted) return;
    await _saveCheckIn(feeling, note);
  }

  Future<String?> _askNote(String initial) {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Daily note'),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'How does your skin feel today?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(null),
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
  }

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final profile = ProfileStore.profile.value;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ContentWidth(
              child: _loading
                  ? const SizedBox(
                      height: 420,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth >= 720;
                        final header = _GreetingCard(
                          greeting: _greeting,
                          profile: profile,
                          onProfileTap: () => selectedTab.value = 4,
                        );
                        final newScan = _NewScanCard(
                          onTap: () => selectedTab.value = 1,
                        );
                        final latest = _LatestScanCard(
                          scan: _latest,
                          onTap: () {
                            if (_latest == null) {
                              selectedTab.value = 1;
                            } else {
                              _openScan(_latest!);
                            }
                          },
                        );
                        final trend = _TrendProgressCard(stats: _stats);
                        final checkIn = _CheckInCard(
                          log: _todayLog,
                          reminderEnabled: profile.reminderEnabled,
                          reminderMinutes: profile.reminderMinutes,
                          saving: _savingLog,
                          onQuickSave: _saveCheckIn,
                          onEdit: _editCheckIn,
                        );

                        if (!wide) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              header,
                              const SizedBox(height: 16),
                              newScan,
                              const SizedBox(height: 16),
                              latest,
                              const SizedBox(height: 16),
                              trend,
                              const SizedBox(height: 16),
                              checkIn,
                              const SizedBox(height: 24),
                            ],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  header,
                                  const SizedBox(height: 16),
                                  newScan,
                                  const SizedBox(height: 16),
                                  latest,
                                ],
                              ),
                            ),
                            const SizedBox(width: 20),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.stretch,
                                children: [
                                  trend,
                                  const SizedBox(height: 16),
                                  checkIn,
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GreetingCard extends StatelessWidget {
  final String greeting;
  final UserProfile profile;
  final VoidCallback onProfileTap;

  const _GreetingCard({
    required this.greeting,
    required this.profile,
    required this.onProfileTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final name = profile.firstName;
    final initials = name.isEmpty
        ? 'DS'
        : name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase();

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary,
            scheme.primary.withValues(alpha: 0.82),
            scheme.secondary,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: scheme.onPrimary.withValues(alpha: 0.16),
                child: Text(
                  initials,
                  style: textTheme.titleMedium?.copyWith(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$greeting${name.isEmpty ? '' : ', $name'}',
                      style: textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      formatDate(DateTime.now()),
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimary.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onProfileTap,
                tooltip: 'Edit profile',
                icon: Icon(Icons.manage_accounts_outlined,
                    color: scheme.onPrimary),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: scheme.onPrimary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              profile.hasName
                  ? 'Skin profile: ${profile.summary}'
                  : 'Welcome. Add your skin profile to get more personal '
                      'advice.',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onPrimary,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NewScanCard extends StatelessWidget {
  final VoidCallback onTap;

  const _NewScanCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.center_focus_strong_rounded,
                  color: scheme.onPrimaryContainer,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('New skin scan', style: textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Take a photo and get a clear severity score.',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_rounded, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _LatestScanCard extends StatelessWidget {
  final ScanRecord? scan;
  final VoidCallback onTap;

  const _LatestScanCard({required this.scan, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final record = scan;

    return SectionCard(
      title: 'Latest scan',
      icon: Icons.monitor_heart_outlined,
      trailing: TextButton(onPressed: onTap, child: Text(record == null ? 'Scan' : 'Open')),
      child: record == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No scans yet. Your first scan shows here with its severity '
                  'trend.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: onTap,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Start your first scan'),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SeverityGauge(
                      score: record.severity,
                      tier: record.tier,
                      size: 92,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            record.conditionLabel,
                            style: textTheme.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${relativeDay(record.createdAt)} at '
                            '${formatTime(record.createdAt)}',
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          if (record.isUncertain) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Icon(Icons.blur_on_rounded,
                                    size: 15, color: AppTheme.warn(context)),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    'Low confidence',
                                    style: textTheme.labelSmall?.copyWith(
                                      color: AppTheme.warn(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SeverityBar(score: record.severity, tier: record.tier),
              ],
            ),
    );
  }
}

class _TrendProgressCard extends StatelessWidget {
  final ScanStats stats;

  const _TrendProgressCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final delta = stats.delta;
    final average = stats.average;
    final tier = average < 30 ? 'low' : (average < 60 ? 'moderate' : 'high');
    final deltaText = delta == null
        ? 'Need two scans to show a change.'
        : delta > 0
            ? 'Up ${delta.abs().round()} points since the last scan.'
            : delta < 0
                ? 'Down ${delta.abs().round()} points since the last scan.'
                : 'No change since the last scan.';

    return SectionCard(
      title: 'Severity trend',
      icon: Icons.insights_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                stats.total == 0 ? '--' : average.round().toString(),
                style: textTheme.headlineMedium?.copyWith(
                  color: tierColorOn(context, tier),
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '/ 100 average',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SeverityBar(
            score: stats.total == 0 ? 0 : average,
            tier: tier,
          ),
          const SizedBox(height: 12),
          Text(
            stats.total == 0
                ? 'Your average severity appears after your first scan.'
                : deltaText,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  value: '${stats.total}',
                  label: 'Total scans',
                ),
              ),
              Expanded(
                child: StatTile(
                  value: stats.uncertainCount.toString(),
                  label: 'Low confidence',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CheckInCard extends StatelessWidget {
  final DailyLog? log;
  final bool reminderEnabled;
  final int reminderMinutes;
  final bool saving;
  final void Function(int feeling, String note) onQuickSave;
  final VoidCallback onEdit;

  const _CheckInCard({
    required this.log,
    required this.reminderEnabled,
    required this.reminderMinutes,
    required this.saving,
    required this.onQuickSave,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final today = log;

    return SectionCard(
      title: 'Daily check-in',
      icon: Icons.today_outlined,
      trailing: today == null
          ? null
          : IconButton(
              onPressed: onEdit,
              tooltip: 'Edit check-in',
              icon: const Icon(Icons.edit_outlined, size: 19),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (reminderEnabled && today == null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.alarm_rounded,
                      size: 18, color: scheme.onPrimaryContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Skin care reminder at '
                      '${formatReminderTime(reminderMinutes)}.',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (today == null) ...[
            Text(
              'How does your skin feel today?',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FeelingButton(
                  icon: Icons.sentiment_dissatisfied_outlined,
                  label: 'Rough',
                  onTap: saving ? null : () => onQuickSave(1, ''),
                ),
                _FeelingButton(
                  icon: Icons.sentiment_neutral_outlined,
                  label: 'Okay',
                  onTap: saving ? null : () => onQuickSave(2, ''),
                ),
                _FeelingButton(
                  icon: Icons.sentiment_satisfied_alt_outlined,
                  label: 'Good',
                  onTap: saving ? null : () => onQuickSave(3, ''),
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    today.feelingLabel,
                    style: textTheme.labelMedium?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Checked in today',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (today.note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(today.note, style: textTheme.bodyMedium),
            ],
            const SizedBox(height: 6),
            Text(
              'Tap the edit icon to add a note or change your mood.',
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _FeelingButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _FeelingButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
    );
  }
}

class _CheckInSheet extends StatefulWidget {
  final DailyLog? initial;

  const _CheckInSheet({this.initial});

  @override
  State<_CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends State<_CheckInSheet> {
  late int _feeling;
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    _feeling = widget.initial?.feeling ?? 2;
    _note = TextEditingController(text: widget.initial?.note ?? '');
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final insets = MediaQuery.viewInsetsOf(context);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + insets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Text('Daily check-in', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            formatDate(DateTime.now()),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Rough'),
                selected: _feeling == 1,
                onSelected: (_) => setState(() => _feeling = 1),
              ),
              ChoiceChip(
                label: const Text('Okay'),
                selected: _feeling == 2,
                onSelected: (_) => setState(() => _feeling = 2),
              ),
              ChoiceChip(
                label: const Text('Good'),
                selected: _feeling == 3,
                onSelected: (_) => setState(() => _feeling = 3),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _note,
            minLines: 3,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              hintText: 'Redness, itching, new products...',
            ),
          ),
          const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_feeling),
              child: const Text('Save check-in'),
            ),
          ],
        ),
      ),
    );
  }
}
