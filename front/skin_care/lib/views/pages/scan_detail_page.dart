import 'package:flutter/material.dart';

import '../../data/notifiers.dart';
import '../../data/scan_repository.dart';
import '../../models/scan_record.dart';
import '../widgets/scan_result_view.dart';
import '../widgets/ui_kit.dart';

class ScanDetailPage extends StatefulWidget {
  final int scanId;

  const ScanDetailPage({super.key, required this.scanId});

  @override
  State<ScanDetailPage> createState() => _ScanDetailPageState();
}

class _ScanDetailPageState extends State<ScanDetailPage> {
  final ScanRepository _repository = ScanRepository.instance;
  ScanRecord? _record;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final record = await _repository.getScan(widget.scanId);
    if (!mounted) return;
    setState(() {
      _record = record;
      _loading = false;
    });
  }

  void _askFollowUp(ScanRecord record) {
    activeScan.value = record;
    selectedTab.value = 1;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _delete() async {
    final record = _record;
    if (record?.id == null) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this scan?',
      message: 'The scan, its images and its chat will be removed from this '
          'device. This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!confirmed) return;

    await _repository.deleteScan(record!.id!);
    scanRevision.value++;
    if (activeScan.value?.id == record.id) {
      activeScan.value = null;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan details'),
        actions: [
          if (_record != null)
            IconButton(
              tooltip: 'Delete scan',
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _record == null
              ? EmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Scan not found',
                  message: 'This scan was removed from this device.',
                  action: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Go back'),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    ScanResultView(
                      record: _record!,
                      showDate: true,
                      onAskFollowUp: () => _askFollowUp(_record!),
                    ),
                  ],
                ),
    );
  }
}
