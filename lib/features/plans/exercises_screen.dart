import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../data/providers/app_providers.dart';

class ExercisesScreen extends ConsumerStatefulWidget {
  const ExercisesScreen({super.key, this.selectionMode = false});
  final bool selectionMode;

  @override
  ConsumerState<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends ConsumerState<ExercisesScreen> {
  String _query = '';
  String? _groupFilter;
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final exercisesAsync = ref.watch(exercisesProvider);
    final groupsAsync = ref.watch(muscleGroupsProvider);
    final groups = groupsAsync.value ?? const <MuscleGroup>[];
    final groupMap = {for (final g in groups) g.id: g.name};
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.selectionMode ? 'Выбрать упражнение' : 'Справочник упражнений',
        ),
        actions: [
          IconButton(
            tooltip: 'Создать упражнение',
            icon: const Icon(Icons.add),
            onPressed: () => _openExerciseDialog(groups),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Поиск упражнения...',
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: const Text('Все'),
                    selected: _groupFilter == null,
                    onSelected: (_) => setState(() => _groupFilter = null),
                  ),
                ),
                for (final g in groups)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(g.name),
                      selected: _groupFilter == g.id,
                      onSelected: (_) => setState(() => _groupFilter = g.id),
                    ),
                  ),
                if (!widget.selectionMode)
                  FilterChip(
                    label: const Text('Архив'),
                    selected: _showArchived,
                    onSelected: (v) => setState(() => _showArchived = v),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: exercisesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Ошибка: $e')),
              data: (all) {
                final filtered = all.where((e) {
                  if (widget.selectionMode && e.isArchived) return false;
                  if (!_showArchived && e.isArchived) return false;
                  if (_groupFilter != null &&
                      e.defaultMuscleGroupId != _groupFilter) {
                    return false;
                  }
                  if (_query.isNotEmpty &&
                      !e.name.toLowerCase().contains(_query)) {
                    return false;
                  }
                  return true;
                }).toList();

                if (filtered.isEmpty) {
                  return const Center(child: Text('Упражнения не найдены'));
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final ex = filtered[i];
                    final tracking = TrackingType.fromDb(ex.trackingType);
                    final meta = [
                      groupMap[ex.defaultMuscleGroupId] ?? '—',
                      tracking.labelRu,
                      if (ex.isArchived) 'в архиве',
                    ].join(' · ');

                    return Card(
                      child: ListTile(
                        title: Text(
                          ex.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            decoration: ex.isArchived
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                        subtitle: Text(
                          meta,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        onTap: widget.selectionMode
                            ? () => Navigator.of(context).pop(ex)
                            : () => _openExerciseDialog(groups, existing: ex),
                        trailing: widget.selectionMode
                            ? const Icon(Icons.add_circle_outline)
                            : PopupMenuButton<String>(
                                onSelected: (v) async {
                                  if (v == 'edit') {
                                    await _openExerciseDialog(
                                      groups,
                                      existing: ex,
                                    );
                                  } else if (v == 'archive') {
                                    await ref
                                        .read(workoutRepositoryProvider)
                                        .setExerciseArchived(
                                          ex.id,
                                          !ex.isArchived,
                                        );
                                  }
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem(
                                    value: 'edit',
                                    child: Text('Редактировать'),
                                  ),
                                  PopupMenuItem(
                                    value: 'archive',
                                    child: Text(
                                      ex.isArchived
                                          ? 'Восстановить'
                                          : 'В архив',
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openExerciseDialog(
    List<MuscleGroup> groups, {
    Exercise? existing,
  }) async {
    if (groups.isEmpty) return;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var selectedGroup = existing?.defaultMuscleGroupId ?? groups.first.id;
    var trackingType = existing != null
        ? TrackingType.fromDb(existing.trackingType)
        : TrackingType.weightReps;
    var loadMode = existing != null
        ? LoadMode.fromDb(existing.loadMode)
        : LoadMode.single;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            existing == null ? 'Новое упражнение' : 'Редактировать упражнение',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Название'),
                  autofocus: true,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedGroup,
                  decoration: const InputDecoration(labelText: 'Группа мышц'),
                  items: [
                    for (final g in groups)
                      DropdownMenuItem(value: g.id, child: Text(g.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => selectedGroup = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TrackingType>(
                  initialValue: trackingType,
                  decoration: const InputDecoration(labelText: 'Тип учёта'),
                  items: [
                    for (final t in TrackingType.values)
                      DropdownMenuItem(value: t, child: Text(t.labelRu)),
                  ],
                  onChanged: (v) {
                    if (v != null) setLocal(() => trackingType = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final repo = ref.read(workoutRepositoryProvider);
                if (existing == null) {
                  await repo.createExercise(
                    name: name,
                    muscleGroupId: selectedGroup,
                    trackingType: trackingType,
                    loadMode: loadMode,
                  );
                } else {
                  await repo.updateExercise(
                    id: existing.id,
                    name: name,
                    muscleGroupId: selectedGroup,
                    trackingType: trackingType,
                    loadMode: loadMode,
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );
  }
}
