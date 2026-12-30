import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../domain/stats_calculator.dart';

class SessionComparisonView extends StatelessWidget {
  const SessionComparisonView({
    super.key,
    required this.comparison,
    this.showHeader = true,
  });

  final SessionComparison comparison;
  final bool showHeader;

  String _fmtDelta(MetricDelta d, String unit) {
    final sign = d.absolute > 0 ? '+' : '';
    final abs = formatNumber(d.absolute, decimals: 1);
    final pct = d.percent == null
        ? ''
        : ' ($sign${d.percent!.toStringAsFixed(0)}%)';
    return '$sign$abs $unit$pct';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${formatShortDate(comparison.currentDate)} '
                    'против ${formatShortDate(comparison.previousDate)}',
                    style: tnum(
                      const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (comparison.tonnageDelta != null)
                        _DeltaPill(
                          'Тоннаж: ${_fmtDelta(comparison.tonnageDelta!, 'кг')}',
                        ),
                      _DeltaPill(
                        'Подходы: ${_fmtDelta(comparison.setsDelta, '')}',
                      ),
                      if (comparison.workoutDurationDelta.current > 0 ||
                          comparison.workoutDurationDelta.previous > 0)
                        _DeltaPill(
                          'Время: ${_fmtDurationDelta(comparison.workoutDurationDelta.absolute)}',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (comparison.exercises.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Нет упражнений для сравнения.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ),
          )
        else
          for (final ex in comparison.exercises)
            _ExerciseComparisonCard(ex: ex),
      ],
    );
  }

  String _fmtDurationDelta(double deltaSec) {
    final sign = deltaSec > 0 ? '+' : (deltaSec < 0 ? '-' : '');
    final absMin = (deltaSec.abs() / 60).round();
    if (absMin == 0) {
      return '$sign${deltaSec.abs().round()}с';
    }
    return '$sign$absMinм';
  }
}

class _ExerciseComparisonCard extends StatelessWidget {
  const _ExerciseComparisonCard({required this.ex});
  final ExerciseComparison ex;

  String _fmtSigned(double v, String unit) {
    final sign = v > 0 ? '+' : '';
    return '$sign${formatNumber(v, decimals: 1)} $unit';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final badges = <String>[];

    switch (ex.status) {
      case ExerciseComparisonStatus.addedInCurrent:
        badges.add('новое');
      case ExerciseComparisonStatus.onlyInPrevious:
        badges.add('не выполнялось');
      case ExerciseComparisonStatus.both:
        if (ex.trackingType == TrackingType.weightReps) {
          final maxD = ex.maxWeightDelta;
          final tonD = ex.tonnageDelta;
          if (maxD != null && maxD.absolute != 0) {
            badges.add('макс ${_fmtSigned(maxD.absolute, 'кг')}');
          }
          if (tonD != null && tonD.absolute != 0) {
            final pct = tonD.percent == null
                ? ''
                : ' (${tonD.absolute > 0 ? '+' : ''}${tonD.percent!.toStringAsFixed(0)}%)';
            badges.add('объём ${_fmtSigned(tonD.absolute, 'кг')}$pct');
          }
          if (badges.isEmpty) badges.add('без изменений');
        } else if (ex.trackingType == TrackingType.bodyweightReps) {
          final rD = ex.repsDelta;
          if (rD != null && rD.absolute != 0) {
            badges.add(_fmtSigned(rD.absolute, 'повт.'));
          } else {
            badges.add('без изменений');
          }
        } else {
          final dD = ex.durationDelta;
          if (dD != null && dD.absolute != 0) {
            badges.add(_fmtSigned(dD.absolute, 'сек'));
          } else {
            badges.add('без изменений');
          }
        }
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    ex.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  alignment: WrapAlignment.end,
                  children: [for (final b in badges) _DeltaPill(b)],
                ),
              ],
            ),
            const SizedBox(height: 6),
            _line(
              'Прошлая',
              ex.previous?.setsCompact ?? '—',
              muted,
              false,
            ),
            const SizedBox(height: 2),
            _line(
              'Текущая',
              ex.current?.setsCompact ?? '—',
              theme.colorScheme.onSurface,
              true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(String label, String value, Color color, bool bold) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 66,
          child: Text(
            label,
            style: TextStyle(fontSize: 11, color: color.withValues(alpha: 0.75)),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: tnum(
              TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DeltaPill extends StatelessWidget {
  const _DeltaPill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: theme.colorScheme.outline, width: 1),
      ),
      child: Text(
        text,
        style: tnum(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}
