import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/notifiers.dart';
import '../../data/scan_repository.dart';
import '../../models/scan_record.dart';
import '../../services/api_service.dart';
import '../widgets/scan_result_view.dart';
import '../widgets/ui_kit.dart';
import 'settings_page.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage>
    with SingleTickerProviderStateMixin {
  final ImagePicker _picker = ImagePicker();
  final ScrollController _scroll = ScrollController();
  late final AnimationController _scanController;

  Uint8List? _imageBytes;
  String _fileName = 'photo.jpg';
  ScanRecord? _result;
  bool _loading = false;
  bool _picking = false;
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
        preferredCameraDevice: CameraDevice.front,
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
        _result = null;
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

  Future<void> _analyze() async {
    final bytes = _imageBytes;
    if (bytes == null || _loading) return;

    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    _scanController.repeat();

    try {
      final result = await ApiService.analyze(
        imageBytes: bytes,
        fileName: _fileName,
      );
      final saved = await ScanRepository.instance.saveScan(
        result: result,
        originalBytes: bytes,
      );
      if (!mounted) return;
      setState(() => _result = saved);
      scanRevision.value++;
      _scrollToEnd();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      _scanController.stop();
      if (mounted) setState(() => _loading = false);
    }
  }

  void _newScan() {
    setState(() {
      _imageBytes = null;
      _result = null;
      _error = null;
    });
  }

  void _askFollowUp(ScanRecord record) {
    activeScan.value = record;
    selectedTab.value = 1;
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

    return Scaffold(
      appBar: AppBar(
        title: const AppBrand(),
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
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Text('Check your skin', style: textTheme.headlineMedium),
          const SizedBox(height: 6),
          Text(
            'Take a clear photo of the area that worries you. You get a '
            'severity score and simple skin care steps.',
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface.withValues(alpha: 0.65),
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          if (_result != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text('Your result', style: textTheme.titleLarge),
                ),
                TextButton.icon(
                  onPressed: _newScan,
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: const Text('New scan'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ScanResultView(
              record: _result!,
              showDate: true,
              onAskFollowUp: () => _askFollowUp(_result!),
            ),
          ] else ...[
            _PreviewCard(
              bytes: _imageBytes,
              loading: _loading,
              scanAnimation: _scanController,
            ),
            if (_loading) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Analyzing your photo. This can take up to 30 seconds.',
                      style: textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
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
                    onPressed: _loading ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _loading ? null : () => _pick(ImageSource.gallery),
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
              label: Text(_imageBytes == null ? 'Add a photo' : 'Analyze photo'),
            ),
            const SizedBox(height: 20),
            const _PhotoTipsCard(),
            const SizedBox(height: 16),
            const DisclaimerCard(
              text: 'DermaScan is a screening aid, not a medical diagnosis. '
                  'Always consult a licensed dermatologist for medical advice.',
            ),
          ],
        ],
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
                      color: scheme.primary.withValues(alpha: 0.7),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No photo yet',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color:
                                scheme.onSurface.withValues(alpha: 0.55),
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
                                      Color(0xFF5EEAD4),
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
