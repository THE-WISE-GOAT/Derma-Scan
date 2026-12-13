// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../widgets/ui_kit.dart';

class OnboardingPage extends StatefulWidget {
  final Future<void> Function() onAccepted;

  const OnboardingPage({super.key, required this.onAccepted});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  bool _accepted = false;
  bool _saving = false;

  Future<void> _continue() async {
    if (!_accepted || _saving) return;
    setState(() => _saving = true);
    await widget.onAccepted();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: scheme.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.spa_outlined,
                size: 34,
                color: scheme.onPrimary,
              ),
            ),
            const SizedBox(height: 24),
            Text('Welcome to DermaScan', style: textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'A quick, private way to check visible skin conditions and get '
              'clear skin care guidance.',
              style: textTheme.bodyLarge?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 28),
            const _FeatureRow(
              icon: Icons.photo_camera_outlined,
              title: 'Scan a photo',
              message: 'Take or pick a close-up photo in good light.',
            ),
            const SizedBox(height: 16),
            const _FeatureRow(
              icon: Icons.insights_outlined,
              title: 'Understand severity',
              message: 'See a clear low, moderate or high severity score.',
            ),
            const SizedBox(height: 16),
            const _FeatureRow(
              icon: Icons.forum_outlined,
              title: 'Ask follow-up questions',
              message: 'Chat about your result with a skin care assistant.',
            ),
            const SizedBox(height: 28),
            SectionCard(
              title: 'Medical disclaimer',
              icon: Icons.gpp_maybe_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DermaScan is a screening aid. It does not diagnose disease '
                    'and it does not replace a doctor.',
                    style: textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Results may be wrong, especially with dark, blurry or '
                    'filtered photos. Never start or stop medical treatment '
                    'because of this app. For pain, bleeding, fast changes or '
                    'any concern, see a licensed dermatologist.',
                    style: textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            CheckboxListTile(
              value: _accepted,
              onChanged: (value) =>
                  setState(() => _accepted = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: Text(
                'I understand this is not a diagnosis and I will consult a '
                'dermatologist for medical advice.',
                style: textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _accepted && !_saving ? _continue : null,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: scheme.primary, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                message,
                style: textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.65),
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
