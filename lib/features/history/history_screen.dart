import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/workout_repository.dart';
import '../../domain/stats_calculator.dart';
import 'session_detail_screen.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  String? _planFilter;
  String? _groupFilter;
  DateTimeRange? _dateRange;

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _dateRange,
    );
    if (picked != null) setState(() => _dateRange = picked);
  }

  @override
  Widget build(BuildContext context) {
    final sessionsAsync = ref.watch(allSessionsProvider);
    final theme = Theme.of(context);

    return sessionsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Ошибка: $e')),
      data: (all) {
        final history = all
            .where(
              (s) =>
                  SessionStatus.fromDb(s.session.status) !=
                  SessionStatus.inProgress,
            )
            .toList();

        final groups = history
            .map((e) => e.session.muscleGroupSnapshot)
            .toSet()
            .toList()
          ..sort();
        final plans = <String, String>{};
        for (final s in history) {
          if (s.session.sourcePlanId != null) {
            plans[s.session.sourcePlanId!] = s.session.planNameSnapshot;
          }
        }

        final filtered = history.where((s) {
          if (_planFilter != null && s.session.sourcePlanId != _planFilter) {
            return false;
          }
          if (_groupFilter != null &&
              s.session.muscleGroupSnapshot != _groupFilter) {
            return false;
          }
          if (_dateRange != null) {
            final start = formatLocalDate(_dateRange!.start);
            final end = formatLocalDate(_dateRange!.end);
            if (s.session.localDate.compareTo(start) < 0 ||
                s.session.localDate.compareTo(end) > 0) {
              return false;
            }
          }
          return true;
        }).toList();

        return Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _pickDateRange,
                    icon: const Icon(Icons.date_range, size: 16),
                    label: Text(
                      _dateRange == null
                          ? 'Даты'
                          : '${formatShortDate(formatLocalDate(_dateRange!.start))}–'
                              '${formatShortDate(formatLocalDate(_dateRange!.end))}',
                    ),
                  ),
                  if (_dateRange != null)
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() => _dateRange = null),
                    ),
                  const SizedBox(width: 8),
                  for (final g in groups)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(g),
                        selected: _groupFilter == g,
                        onSelected: (v) =>
                            setState(() => _groupFilter = v ? g : null),
                      ),
                    ),
                  for (final p in plans.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        label: Text(p.value),
                        selected: _planFilter == p.key,
                        onSelected: (v) =>
                            setState(() => _planFilter = v ? p.key : null),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'История тренировок пуста.',
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) =>
                          _buildCard(filtered[i], theme),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCard(
    SessionWithDetails s,
    ThemeData theme,
  ) {
    final calc = s.toCalcSession();
    final status = SessionStatus.fromDb(s.session.status);
    final metrics = StatsCalculator.calculateForSessions([calc]);
    final volumeText = status == SessionStatus.cancelled
        ? 'отменена'
        : metrics.hasWeightReps
            ? '${formatNumber(metrics.tonnageKg)} кг'
            : metrics.bodyweightReps > 0
                ? '${metrics.bodyweightReps} повт.'
                : '${metrics.durationTotalSec} сек';

    return Card(
      child: ListTile(
        title: Text(
          s.session.planNameSnapshot,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            decoration: status == SessionStatus.cancelled
                ? TextDecoration.lineThrough
                : null,
          ),
        ),
        subtitle: Text(
          '${formatDisplayDate(s.session.localDate)} · '
          '${s.session.muscleGroupSnapshot} · '
          '${formatDurationSec(calc.durationSec)}',
          style: tnum(
            TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        trailing: Text(
          volumeText,
          style: tnum(const TextStyle(fontWeight: FontWeight.w700)),
        ),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SessionDetailScreen(sessionId: s.session.id),
            ),
          );
        },
      ),
    );
  }
}
