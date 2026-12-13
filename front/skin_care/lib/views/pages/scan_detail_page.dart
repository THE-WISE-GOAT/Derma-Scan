// ignore: deprecated_member_use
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
  final TextEditingController _notes = TextEditingController();

  ScanRecord? _record;
  bool _loading = true;
  bool _savingNote = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final record = await _repository.getScan(widget.scanId);
    if (!mounted) return;
    setState(() {
      _record = record;
      _notes.text = record?.notes ?? '';
      _loading = false;
    });
  }

  Future<void> _saveNote() async {
    final record = _record;
    if (record == null || record.id == null || _savingNote) return;
    setState(() => _savingNote = true);
    await _repository.updateNotes(record.id!, _notes.text);
    if (!mounted) return;
    setState(() {
      _record = record.copyWith(notes: _notes.text.trim());
      _savingNote = false;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Note saved.')));
  }

  void _askFollowUp(ScanRecord record) {
    activeScan.value = record;
    selectedTab.value = 3;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _delete() async {
    final record = _record;
    if (record == null || record.id == null) return;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this scan?',
      message: 'The scan, its images and its chat will be removed from this '
          'device. This cannot be undone.',
      confirmLabel: 'Delete',
    );
    if (!confirmed) return;

    await _repository.deleteScan(record.id!);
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
      body: SafeArea(
        bottom: false,
        child: _loading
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
                : ContentWidth(
                    maxWidth: 900,
                    child: ListView(
                      children: [
                        ScanResultView(
                          record: _record!,
                          showDate: true,
                          onAskFollowUp: () => _askFollowUp(_record!),
                        ),
                        const SizedBox(height: 14),
                        SectionCard(
                          title: 'Personal notes',
                          icon: Icons.edit_note_rounded,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: _notes,
                                minLines: 3,
                                maxLines: 8,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                decoration: const InputDecoration(
                                  hintText: 'Products used, itching, changes '
                                      'you notice...',
                                ),
                              ),
                              const SizedBox(height: 12),
                              Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.icon(
                                  onPressed: _savingNote ? null : _saveNote,
                                  icon: _savingNote
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.check_rounded),
                                  label: const Text('Save note'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
      ),
    );
  }
}
