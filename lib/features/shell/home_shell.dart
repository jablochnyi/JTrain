import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../calendar/calendar_screen.dart';
import '../history/history_screen.dart';
import '../plans/plans_screen.dart';
import '../settings/settings_screen.dart';
import '../stats/stats_screen.dart';
import '../workout/active_workout_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _tabIndex = 0;

  static const _titles = ['Календарь', 'Планы', 'История', 'Статистика'];

  @override
  Widget build(BuildContext context) {
    final activeSessionAsync = ref.watch(activeSessionProvider);
    final activeSession = activeSessionAsync.value;
    final body = switch (_tabIndex) {
      0 => const CalendarScreen(),
      1 => const PlansScreen(),
      2 => const HistoryScreen(),
      _ => const StatsScreen(),
    };

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tabIndex]),
        actions: [
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (activeSession != null)
            _ActiveSessionBanner(
              sessionId: activeSession.id,
              planName: activeSession.planNameSnapshot,
              startedAtUtc: activeSession.startedAtUtc,
            ),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: Theme.of(context).colorScheme.outline),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: 'Календарь',
            ),
            NavigationDestination(
              icon: Icon(Icons.list_alt_outlined),
              selectedIcon: Icon(Icons.list_alt),
              label: 'Планы',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history),
              label: 'История',
            ),
            NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Статистика',
            ),
          ],
        ),
      ),
    );
  }
}

class _ActiveSessionBanner extends StatefulWidget {
  const _ActiveSessionBanner({
    required this.sessionId,
    required this.planName,
    required this.startedAtUtc,
  });

  final String sessionId;
  final String planName;
  final int startedAtUtc;

  @override
  State<_ActiveSessionBanner> createState() => _ActiveSessionBannerState();
}

class _ActiveSessionBannerState extends State<_ActiveSessionBanner> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final elapsedSec = (nowUtcMs() - widget.startedAtUtc) ~/ 1000;
    return Material(
      color: scheme.primary,
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => ActiveWorkoutScreen(sessionId: widget.sessionId),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.play_arrow, color: scheme.onPrimary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Активная: ${widget.planName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                formatDurationClock(elapsedSec),
                style: tnum(
                  TextStyle(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, color: scheme.onPrimary, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
