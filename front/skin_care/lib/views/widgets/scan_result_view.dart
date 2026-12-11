import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/scan_record.dart';
import '../../modules/formatters.dart';
import 'ui_kit.dart';

class ScanResultView extends StatefulWidget {
  final ScanRecord record;
  final VoidCallback? onAskFollowUp;
  final bool showDate;

  const ScanResultView({
    super.key,
    required this.record,
    this.onAskFollowUp,
    this.showDate = false,
  });

  @override
  State<ScanResultView> createState() => _ScanResultViewState();
}

class _ScanResultViewState extends State<ScanResultView> {
  bool _showAnnotated = true;

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final hasOriginal = record.originalImagePath != null;
    final hasAnnotated = record.annotatedImagePath != null;
    final canToggle = hasOriginal && hasAnnotated;
    final useAnnotated = hasAnnotated && (_showAnnotated || !hasOriginal);
    final imagePath = useAnnotated ? record.annotatedImagePath : record.originalImagePath;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ScanImageCard(
          imagePath: imagePath,
          canToggle: canToggle,
          showAnnotated: _showAnnotated,
          onChanged: (value) => setState(() => _showAnnotated = value),
        ),
        const SizedBox(height: 14),
        _SeverityCard(record: record, showDate: widget.showDate),
        if (record.detections.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: 'Detected conditions',
            icon: Icons.biotech_outlined,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: record.detections
                  .map(
                    (detection) => ConfidenceChip(
                      label: prettyLabel(detection.label),
                      confidence: detection.confidence,
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
        if (record.isUncertain) ...[
          const SizedBox(height: 14),
          const _UncertainCard(),
        ],
        if (record.recommendations.summary.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: 'What this means',
            icon: Icons.notes_rounded,
            child: Text(record.recommendations.summary),
          ),
        ],
        if (record.recommendations.routine.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: 'Daily routine',
            icon: Icons.checklist_rounded,
            child: Column(
              children: [
                for (var i = 0; i < record.recommendations.routine.length; i++)
                  _RoutineStep(
                    number: i + 1,
                    text: record.recommendations.routine[i],
                    isLast:
                        i == record.recommendations.routine.length - 1,
                  ),
              ],
            ),
          ),
        ],
        if (record.recommendations.ingredients.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: 'Ingredients to look for',
            icon: Icons.science_outlined,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: record.recommendations.ingredients
                  .map(
                    (ingredient) => Chip(label: Text(ingredient)),
                  )
                  .toList(),
            ),
          ),
        ],
        if (record.recommendations.seeDermatologist.isNotEmpty) ...[
          const SizedBox(height: 14),
          _DermatologistCard(
            text: record.recommendations.seeDermatologist,
          ),
        ],
        if (widget.onAskFollowUp != null) ...[
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: widget.onAskFollowUp,
            icon: const Icon(Icons.forum_outlined),
            label: const Text('Ask AI follow-up about this scan'),
          ),
        ],
        const SizedBox(height: 18),
        DisclaimerCard(
          text: record.disclaimer.isEmpty
              ? 'This is an automated screening tool, not a medical diagnosis. '
                  'Always consult a licensed dermatologist.'
              : record.disclaimer,
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _ScanImageCard extends StatelessWidget {
  final String? imagePath;
  final bool canToggle;
  final bool showAnnotated;
  final ValueChanged<bool> onChanged;

  const _ScanImageCard({
    required this.imagePath,
    required this.canToggle,
    required this.showAnnotated,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Container(
              color: scheme.surface,
              child: imagePath == null
                  ? Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        color: scheme.onSurface.withValues(alpha: 0.4),
                        size: 36,
                      ),
                    )
                  : Image.file(
                      File(imagePath!),
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stack) => Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: scheme.onSurface.withValues(alpha: 0.4),
                          size: 36,
                        ),
                      ),
                    ),
            ),
          ),
          if (canToggle)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      showAnnotated ? 'AI marked areas' : 'Your photo',
                      style: textTheme.bodySmall,
                    ),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('AI view'),
                      ),
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('Original'),
                      ),
                    ],
                    selected: {showAnnotated},
                    onSelectionChanged: (values) => onChanged(values.first),
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      textStyle: WidgetStatePropertyAll(
                        textTheme.labelSmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SeverityCard extends StatelessWidget {
  final ScanRecord record;
  final bool showDate;

  const _SeverityCard({required this.record, required this.showDate});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final color = tierColor(record.tier);

    return SectionCard(
      title: 'Severity',
      icon: Icons.speed_rounded,
      child: Column(
        children: [
          Row(
            children: [
              SeverityGauge(score: record.severity, tier: record.tier),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tierContainerColor(context, record.tier),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${record.tierLabel} severity',
                        style: textTheme.labelMedium?.copyWith(color: color),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      record.conditionLabel,
                      style: textTheme.bodyMedium,
                    ),
                    if (showDate)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          formatDateTime(record.createdAt),
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: record.severity.clamp(0, 100) / 100,
              minHeight: 8,
              color: color,
              backgroundColor: color.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }
}

class _UncertainCard extends StatelessWidget {
  const _UncertainCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    const accent = Color(0xFFD97706);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.blur_on_rounded, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Low confidence result',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'The model is not sure about this photo. Use bright, even '
                  'light and a close-up of the skin. A dermatologist can '
                  'give a reliable answer.',
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.8),
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DermatologistCard extends StatelessWidget {
  final String text;

  const _DermatologistCard({required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.medical_services_outlined, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'When to see a dermatologist',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(text, style: textTheme.bodySmall?.copyWith(height: 1.45)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutineStep extends StatelessWidget {
  final int number;
  final String text;
  final bool isLast;

  const _RoutineStep({
    required this.number,
    required this.text,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: textTheme.labelMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(text, style: textTheme.bodyMedium),
            ),
          ),
        ],
      ),
    );
  }
}
