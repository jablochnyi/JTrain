import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/stats_calculator.dart';
import 'session_comparison_view.dart';

class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  StatsPeriod _period = StatsPeriod.week;
  DateTime _anchor = DateTime.now();
  String? _cmpPlanId;
  String? _cmpCurrentSessionId;
  String? _cmpPreviousSessionId;

  void _shift(int delta) {
    setState(() {
      _anchor = switch (_period) {
        StatsPeriod.day => _anchor.add(Duration(days: delta)),
        StatsPeriod.week => _anchor.add(Duration(days: delta * 7)),
        StatsPeriod.month => DateTime(_anchor.year, _anchor.month + delta, 1),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(allSessionsProvider);
    final theme = Theme.of(context);

    final curRange = StatsCalculator.periodRange(_period, _anchor);
    final prevRange = StatsCalculator.previousPeriodRange(_period, _anchor);

    return sessionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Ошибка: $e')),
      data: (all) {
        final calcSessions = all.map((e) => e.toCalcSession()).toList();
        final curSessions =
            calcSessions.where((s) => curRange.contains(s.localDate)).toList();
        final curMetrics = StatsCalculator.calculateForSessions(curSessions);
        final comparisons = StatsCalculator.comparePlans(
          allSessions: calcSessions,
          currentRange: curRange,
          previousRange: prevRange,
        );

        final rangeTitle = _period == StatsPeriod.day
            ? formatDisplayDate(curRange.startDate)
            : '${formatShortDate(curRange.startDate)} – ${formatShortDate(curRange.endDate)}';

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<StatsPeriod>(
              segments: [
                for (final p in StatsPeriod.values)
                  ButtonSegment(value: p, label: Text(p.labelRu)),
              ],
              selected: {_period},
              onSelectionChanged: (s) => setState(() => _period = s.first),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                IconButton(
                  onPressed: () => _shift(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    rangeTitle,
                    textAlign: TextAlign.center,
                    style: tnum(
                      const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _shift(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Тренировки',
                    value: '${curMetrics.sessionCount}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MetricTile(
                    label: 'Тоннаж',
                    value: curMetrics.hasWeightReps
                        ? '${formatNumber(curMetrics.tonnageKg)} кг'
                        : '—',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: 'Подходы',
                    value: '${curMetrics.completedSets}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MetricTile(
                    label: 'Время',
                    value: formatDurationSec(
                      curMetrics.totalWorkoutDurationSec == 0
                          ? null
                          : curMetrics.totalWorkoutDurationSec,
                    ),
                  ),
                ),
              ],
            ),
            if (curMetrics.bodyweightReps > 0 ||
                curMetrics.durationTotalSec > 0) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _MetricTile(
                      label: 'Свой вес',
                      value: '${curMetrics.bodyweightReps} повт.',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _MetricTile(
                      label: 'На время',
                      value: '${curMetrics.durationTotalSec} сек',
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            _buildChart(curSessions, curRange, theme),
            const SizedBox(height: 20),
            Text(
              'Сравнение планов с прошлым периодом',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (comparisons.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Нет завершённых тренировок по планам для сравнения.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              for (final cmp in comparisons) _buildComparisonCard(cmp, theme),
            const SizedBox(height: 20),
            Text(
              'Сравнение тренировок по упражнениям',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            _buildWorkoutComparisonSection(calcSessions, theme),
          ],
        );
      },
    );
  }

  Widget _buildChart(
    List<CalcSession> curSessions,
    LocalDateRange curRange,
    ThemeData theme,
  ) {
    final start = parseLocalDate(curRange.startDate);
    final end = parseLocalDate(curRange.endDate);
    final days = <String>[];
    for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      days.add(formatLocalDate(d));
    }

    final tonnageByDay = <String, double>{};
    for (final s in curSessions) {
      if (s.status != SessionStatus.completed) continue;
      final m = StatsCalculator.calculateForSessions([s]);
      tonnageByDay[s.localDate] = (tonnageByDay[s.localDate] ?? 0) + m.tonnageKg;
    }

    final maxVal = tonnageByDay.values.fold<double>(0, (a, b) => b > a ? b : a);
    final fg = theme.colorScheme.primary;
    final outline = theme.colorScheme.outline;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Тоннаж по дням (кг)',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: maxVal == 0
                  ? Center(
                      child: Text(
                        'Нет силового тоннажа за выбранный период',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : BarChart(
                      BarChartData(
                        maxY: maxVal * 1.15,
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: false,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: outline,
                            strokeWidth: 0.7,
                          ),
                        ),
                        borderData: FlBorderData(
                          show: true,
                          border: Border(
                            bottom: BorderSide(color: outline, width: 1),
                            left: BorderSide(color: outline, width: 1),
                          ),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 42,
                              getTitlesWidget: (v, _) => Text(
                                formatNumber(v),
                                style: tnum(const TextStyle(fontSize: 10)),
                              ),
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              getTitlesWidget: (v, _) {
                                final idx = v.toInt();
                                if (idx < 0 || idx >= days.length) {
                                  return const SizedBox.shrink();
                                }
                                if (days.length > 10 &&
                                    idx % 5 != 0 &&
                                    idx != days.length - 1) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    days.length <= 7
                                        ? weekdayShortRu[
                                            parseLocalDate(days[idx]).weekday -
                                                1]
                                        : '${parseLocalDate(days[idx]).day}',
                                    style: tnum(const TextStyle(fontSize: 10)),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        barGroups: [
                          for (var i = 0; i < days.length; i++)
                            BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: tonnageByDay[days[i]] ?? 0,
                                  color: fg,
                                  width: days.length > 14 ? 5 : 14,
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(2),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWorkoutComparisonSection(
    List<CalcSession> allSessions,
    ThemeData theme,
  ) {
    final completed = allSessions
        .where(
          (s) => s.status == SessionStatus.completed && s.sourcePlanId != null,
        )
        .toList();

    final planNames = <String, String>{};
    final byPlan = <String, List<CalcSession>>{};
    for (final s in completed) {
      final pid = s.sourcePlanId!;
      planNames.putIfAbsent(pid, () => s.planNameSnapshot);
      (byPlan[pid] ??= []).add(s);
    }

    final comparablePlanIds =
        byPlan.entries.where((e) => e.value.length >= 2).map((e) => e.key).toList();

    if (comparablePlanIds.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'Выполните хотя бы две тренировки по одному плану, чтобы '
            'сравнить результаты по каждому упражнению.',
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final selectedPlanId = comparablePlanIds.contains(_cmpPlanId)
        ? _cmpPlanId!
        : comparablePlanIds.first;
    final sessionsForPlan = byPlan[selectedPlanId]!
      ..sort((a, b) => b.startedAtUtc.compareTo(a.startedAtUtc));

    final curSession = sessionsForPlan.firstWhere(
      (s) => s.id == _cmpCurrentSessionId,
      orElse: () => sessionsForPlan[0],
    );
    final prevCandidates =
        sessionsForPlan.where((s) => s.id != curSession.id).toList();
    final prevSession = prevCandidates.firstWhere(
      (s) => s.id == _cmpPreviousSessionId,
      orElse: () => prevCandidates.first,
    );

    final comparison = StatsCalculator.compareSessions(
      current: curSession,
      previous: prevSession,
    );

    String sessionLabel(CalcSession s) =>
        '${formatDisplayDate(s.localDate)} · ${formatTimeFromUtcMs(s.startedAtUtc)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: selectedPlanId,
          decoration: const InputDecoration(labelText: 'План тренировок'),
          items: [
            for (final pid in comparablePlanIds)
              DropdownMenuItem(value: pid, child: Text(planNames[pid] ?? pid)),
          ],
          onChanged: (v) {
            if (v == null) return;
            setState(() {
              _cmpPlanId = v;
              _cmpCurrentSessionId = null;
              _cmpPreviousSessionId = null;
            });
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('prev_${selectedPlanId}_${curSession.id}'),
                initialValue: prevSession.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Прошлая'),
                items: [
                  for (final s in prevCandidates)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text(
                        sessionLabel(s),
                        overflow: TextOverflow.ellipsis,
                        style: tnum(const TextStyle(fontSize: 12)),
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _cmpPreviousSessionId = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                key: ValueKey('cur_$selectedPlanId'),
                initialValue: curSession.id,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Текущая'),
                items: [
                  for (final s in sessionsForPlan)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text(
                        sessionLabel(s),
                        overflow: TextOverflow.ellipsis,
                        style: tnum(const TextStyle(fontSize: 12)),
                      ),
                    ),
                ],
                onChanged: (v) {
                  setState(() {
                    _cmpCurrentSessionId = v;
                    if (_cmpPreviousSessionId == v) {
                      _cmpPreviousSessionId = null;
                    }
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SessionComparisonView(comparison: comparison),
      ],
    );
  }

  Widget _buildComparisonCard(PlanComparison cmp, ThemeData theme) {
    String fmtDelta(MetricDelta d, String unit) {
      final sign = d.absolute > 0 ? '+' : '';
      final pct = d.percent == null
          ? 'новый'
          : '$sign${d.percent!.toStringAsFixed(0)}%';
      return '$sign${formatNumber(d.absolute)} $unit ($pct)';
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              cmp.planName,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            _cmpRow(
              'Тоннаж',
              cmp.tonnageDelta == null
                  ? 'N/A'
                  : '${formatNumber(cmp.current.tonnageKg)} кг · '
                      '${fmtDelta(cmp.tonnageDelta!, 'кг')}',
            ),
            if (cmp.current.bodyweightReps > 0 ||
                cmp.previous.bodyweightReps > 0)
              _cmpRow(
                'Свой вес',
                '${cmp.current.bodyweightReps} · '
                    '${fmtDelta(cmp.bodyweightDelta, 'повт.')}',
              ),
            if (cmp.current.durationTotalSec > 0 ||
                cmp.previous.durationTotalSec > 0)
              _cmpRow(
                'На время',
                '${cmp.current.durationTotalSec} с · '
                    '${fmtDelta(cmp.durationExerciseDelta, 'с')}',
              ),
            _cmpRow(
              'Подходы',
              '${cmp.current.completedSets} · '
                  '${fmtDelta(cmp.setsDelta, 'подх.')}',
            ),
            _cmpRow(
              'Длительность',
              '${formatDurationSec(cmp.current.totalWorkoutDurationSec)} · '
                  '${fmtDelta(cmp.workoutDurationDelta, 'с')}',
            ),
          ],
        ),
      ),
    );
  }

  Widget _cmpRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: const TextStyle(fontSize: 12)),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: tnum(
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: tnum(
                theme.textTheme.titleMedium!.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
