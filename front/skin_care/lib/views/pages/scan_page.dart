import 'dart:io';
import 'dart:typed_data';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../data/notifiers.dart';
import '../../data/scan_repository.dart';
import '../../models/analyze_result.dart';
import '../../models/scan_record.dart';
import '../../services/api_service.dart';
import '../widgets/scan_result_view.dart';
import '../widgets/ui_kit.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _DraftScan {
  final AnalyzeResult result;
  final ScanRecord record;

  const _DraftScan({required this.result, required this.record});
}

class _ScanPageState extends State<ScanPage>
    with SingleTickerProviderStateMixin {
  final ImagePicker _picker = ImagePicker();
  final ScrollController _scroll = ScrollController();
  late final AnimationController _scanController;

  Uint8List? _imageBytes;
  String _fileName = 'photo.jpg';
  _DraftScan? _draft;
  ScanRecord? _saved;
  AnalyzeProgress? _progress;
  bool _loading = false;
  bool _picking = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
  }

  @override
  void dispose() {
    _scanController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1600,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > 10 * 1024 * 1024) {
        setState(() => _error = 'This photo is too large. Pick a smaller file.');
        return;
      }

      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _fileName = picked.name.isNotEmpty ? picked.name : 'photo.jpg';
        _draft = null;
        _saved = null;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = source == ImageSource.camera
            ? 'Could not open the camera. Allow camera access in your phone '
                'settings and try again.'
            : 'Could not open the gallery. Allow photo access in your phone '
                'settings and try again.';
      });
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<_DraftScan> _writeDraft(AnalyzeResult result, Uint8List original) async {
    final dir = await getTemporaryDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final originalFile = File(p.join(dir.path, 'draft_$stamp.jpg'));
    await originalFile.writeAsBytes(original, flush: true);

    String? annotatedPath;
    if (result.annotatedImage != null) {
      final isJpeg = result.annotatedMime.contains('jpeg') ||
          result.annotatedMime.contains('jpg');
      final annotatedFile = File(
        p.join(dir.path, 'draft_${stamp}_annotated.${isJpeg ? 'jpg' : 'webp'}'),
      );
      await annotatedFile.writeAsBytes(result.annotatedImage!, flush: true);
      annotatedPath = annotatedFile.path;
    }

    return _DraftScan(
      result: result,
      record: ScanRecord(
        createdAt: DateTime.now(),
        severity: result.severity,
        tier: result.tier,
        isUncertain: result.isUncertain,
        conditions: result.conditions,
        detections: result.detections,
        recommendations: result.recommendations,
        disclaimer: result.disclaimer,
        originalImagePath: originalFile.path,
        annotatedImagePath: annotatedPath,
      ),
    );
  }

  Future<void> _analyze() async {
    final bytes = _imageBytes;
    if (bytes == null || _loading) return;

    setState(() {
      _loading = true;
      _error = null;
      _draft = null;
      _saved = null;
      _progress = const AnalyzeProgress(
        AnalyzeStage.preparing,
        'Preparing your photo...',
        0.15,
      );
    });
    _scanController.repeat();

    try {
      final result = await ApiService.analyze(
        imageBytes: bytes,
        fileName: _fileName,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );
      final draft = await _writeDraft(result, bytes);
      if (!mounted) return;
      setState(() => _draft = draft);
      _scrollToEnd();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      _scanController.stop();
      if (mounted) {
        setState(() {
          _loading = false;
          _progress = null;
        });
      }
    }
  }

  Future<ScanRecord?> _save() async {
    final saved = _saved;
    if (saved != null) return saved;
    final draft = _draft;
    final bytes = _imageBytes;
    if (draft == null || bytes == null || _saving) return null;

    setState(() => _saving = true);
    try {
      final record = await ScanRepository.instance.saveScan(
        result: draft.result,
        originalBytes: bytes,
        originalFileName: _fileName,
      );
      if (!mounted) return record;
      setState(() => _saved = record);
      scanRevision.value++;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Scan saved to history.')));
      return record;
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save the scan.');
      return null;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _discuss() async {
    final record = await _save();
    if (record == null || !mounted) return;
    activeScan.value = record;
    selectedTab.value = 3;
  }

  Future<void> _newScan() async {
    final draft = _draft;
    if (draft != null) {
      for (final path in [
        draft.record.originalImagePath,
        draft.record.annotatedImagePath,
      ]) {
        if (path == null) continue;
        try {
          final file = File(path);
          if (await file.exists()) await file.delete();
        } catch (_) {
          // A leftover temp file is harmless.
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _imageBytes = null;
      _draft = null;
      _saved = null;
      _error = null;
      _progress = null;
      _fileName = 'photo.jpg';
    });
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final record = _saved ?? _draft?.record;

    return Scaffold(
      appBar: AppBar(title: const AppBrand()),
      body: SafeArea(
        bottom: false,
        child: ContentWidth(
          child: ListView(
            controller: _scroll,
            children: [
              Text('Check your skin', style: textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text(
                'Take a clear photo of the area that worries you. You get a '
                'severity score and simple skin care steps.',
                style: textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              if (record != null) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text('Your result', style: textTheme.titleLarge),
                    ),
                    TextButton.icon(
                      onPressed: _loading ? null : _newScan,
                      icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                      label: const Text('New scan'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ScanResultView(record: record, showDate: true),
                const SizedBox(height: 14),
                if (_saved == null)
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bookmark_add_outlined),
                    label: Text(_saving ? 'Saving...' : 'Save Scan'),
                  )
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_outline_rounded,
                            color: scheme.onPrimaryContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Saved to your history and calendar.',
                            style: textTheme.bodySmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _discuss,
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Discuss in Chat'),
                ),
              ] else ...[
                _PreviewCard(
                  bytes: _imageBytes,
                  loading: _loading,
                  scanAnimation: _scanController,
                ),
                if (_loading && _progress != null) ...[
                  const SizedBox(height: 14),
                  _AnalysisProgress(progress: _progress!),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  ErrorCard(
                    message: _error!,
                    onRetry: _imageBytes != null ? _analyze : null,
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed:
                            _loading ? null : () => _pick(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Camera'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _loading
                            ? null
                            : () => _pick(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Gallery'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed:
                      _imageBytes == null || _loading ? null : _analyze,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label:
                      Text(_imageBytes == null ? 'Add a photo' : 'Analyze photo'),
                ),
                const SizedBox(height: 20),
                const _PhotoTipsCard(),
                const SizedBox(height: 16),
                const DisclaimerCard(
                  text: 'DermaScan is a screening aid, not a medical diagnosis. '
                      'Always consult a licensed dermatologist for medical '
                      'advice.',
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnalysisProgress extends StatelessWidget {
  final AnalyzeProgress progress;

  const _AnalysisProgress({required this.progress});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final stage = progress.stage;

    int step = 0;
    if (stage == AnalyzeStage.waking) step = 1;
    if (stage == AnalyzeStage.processing) step = 2;
    if (stage == AnalyzeStage.done) step = 3;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  stage == AnalyzeStage.waking
                      ? 'Waiting for the server'
                      : 'Analysing your photo',
                  style: textTheme.titleSmall,
                ),
              ),
              Text(
                'Step ${step.clamp(1, 3)} of 3',
                style: textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress.value,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _StepDot(label: 'Upload', active: step >= 1),
              _StepLine(active: step >= 2),
              _StepDot(label: 'Detect', active: step >= 2),
              _StepLine(active: step >= 3),
              _StepDot(label: 'Advice', active: step >= 3),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            progress.message,
            style: textTheme.bodySmall?.copyWith(
              color: stage == AnalyzeStage.waking
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  final String label;
  final bool active;

  const _StepDot({required this.label, required this.active});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: active ? scheme.primary : scheme.onSurfaceVariant,
              ),
        ),
      ],
    );
  }
}

class _StepLine extends StatelessWidget {
  final bool active;

  const _StepLine({required this.active});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Container(
          height: 2,
          color: active ? scheme.primary : scheme.outlineVariant,
        ),
      ),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  final Uint8List? bytes;
  final bool loading;
  final Animation<double> scanAnimation;

  const _PreviewCard({
    required this.bytes,
    required this.loading,
    required this.scanAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: bytes == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_a_photo_outlined,
                      size: 34,
                      color: scheme.primary.withValues(alpha: 0.8),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No photo yet',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(bytes!, fit: BoxFit.cover),
                  if (loading)
                    AnimatedBuilder(
                      animation: scanAnimation,
                      builder: (context, _) {
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(
                              color: Colors.black.withValues(alpha: 0.25),
                            ),
                            Align(
                              alignment: Alignment(
                                0,
                                -1 + 2 * scanAnimation.value,
                              ),
                              child: Container(
                                height: 3,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Colors.transparent,
                                      Color(0xFF2DD4BF),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                ],
              ),
      ),
    );
  }
}

class _PhotoTipsCard extends StatelessWidget {
  const _PhotoTipsCard();

  @override
  Widget build(BuildContext context) {
    return const SectionCard(
      title: 'Photo tips',
      icon: Icons.tips_and_updates_outlined,
      child: Column(
        children: [
          _TipRow(
            icon: Icons.wb_sunny_outlined,
            text: 'Good lighting: face a window or use soft light.',
          ),
          SizedBox(height: 12),
          _TipRow(
            icon: Icons.center_focus_strong_outlined,
            text: 'Close-up: fill the frame with the skin area.',
          ),
          SizedBox(height: 12),
          _TipRow(
            icon: Icons.no_photography_outlined,
            text: 'No filters, makeup or heavy shadows.',
          ),
        ],
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _TipRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: scheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}
