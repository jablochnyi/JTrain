import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/enums.dart';
import '../../core/database/app_database.dart';
import '../../core/theme/mono_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../data/providers/app_providers.dart';
import '../../data/repositories/workout_repository.dart';
import 'exercises_screen.dart';

class _EditablePlanItem {
  _EditablePlanItem({
    required this.exercise,
    required this.targetSets,
    required this.targetRepsOrSec,
  });

  final Exercise exercise;
  int targetSets;
  int targetRepsOrSec;
}

class PlanEditorScreen extends ConsumerStatefulWidget {
  const PlanEditorScreen({super.key, this.existing});
  final PlanWithDetails? existing;

  @override
  ConsumerState<PlanEditorScreen> createState() => _PlanEditorScreenState();
}

class _PlanEditorScreenState extends ConsumerState<PlanEditorScreen> {
  late final TextEditingController _nameCtrl;
  String? _muscleGroupId;
  late final List<_EditablePlanItem> _items;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.existing?.plan.name ?? '');
    _muscleGroupId = widget.existing?.plan.primaryMuscleGroupId;
    _items = [
      if (widget.existing != null)
        for (final it in widget.existing!.items)
          _EditablePlanItem(
            exercise: it.exercise,
            targetSets: it.item.targetSets,
            targetRepsOrSec: it.item.targetRepsOrSec,
          ),
    ];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _addExercise() async {
    final picked = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(
        builder: (_) => const ExercisesScreen(selectionMode: true),
      ),
    );
    if (picked == null) return;
    final tracking = TrackingType.fromDb(picked.trackingType);
    setState(() {
      _items.add(
        _EditablePlanItem(
          exercise: picked,
          targetSets: 3,
          targetRepsOrSec: tracking == TrackingType.duration ? 45 : 10,
        ),
      );
    });
  }

  Future<void> _save(List<MuscleGroup> groups) async {
    final name = _nameCtrl.text.trim();
    final groupId = _muscleGroupId ?? (groups.isNotEmpty ? groups.first.id : null);
    if (name.isEmpty || groupId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Укажите название плана')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await ref.read(workoutRepositoryProvider).savePlan(
            existingId: widget.existing?.plan.id,
            name: name,
            primaryMuscleGroupId: groupId,
            items: _items
                .map(
                  (e) => PlanItemDraft(
                    exerciseId: e.exercise.id,
                    targetSets: e.targetSets,
                    targetRepsOrSec: e.targetRepsOrSec,
                  ),
                )
                .toList(),
          );
      if (mounted) Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(muscleGroupsProvider).value ?? const <MuscleGroup>[];
    final selectedGroup =
        _muscleGroupId ?? (groups.isNotEmpty ? groups.first.id : null);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Новый план' : 'Редактирование'),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => _save(groups),
            child: const Text('Сохранить'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Название плана'),
          ),
          const SizedBox(height: 12),
          if (groups.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: selectedGroup,
              decoration:
                  const InputDecoration(labelText: 'Основная группа мышц'),
              items: [
                for (final g in groups)
                  DropdownMenuItem(value: g.id, child: Text(g.name)),
              ],
              onChanged: (v) => setState(() => _muscleGroupId = v),
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Text(
                'Упражнения (${_items.length})',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: _addExercise,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Добавить'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_items.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).colorScheme.outline),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                'Пока нет упражнений. Нажмите «Добавить», чтобы собрать план.',
                textAlign: TextAlign.center,
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _items.length,
              onReorderItem: (oldIdx, newIdx) {
                setState(() {
                  final item = _items.removeAt(oldIdx);
                  _items.insert(newIdx, item);
                });
              },
              itemBuilder: (ctx, i) {
                final it = _items[i];
                final tracking = TrackingType.fromDb(it.exercise.trackingType);
                final unitLabel =
                    tracking == TrackingType.duration ? 'сек' : 'повт';
                final prevResult = ref
                    .watch(
                      previousExerciseResultProvider((
                        exerciseId: it.exercise.id,
                        excludeSessionId: null,
                      )),
                    )
                    .value;
                return Card(
                  key: ValueKey('${it.exercise.id}_$i'),
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.drag_handle, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                it.exercise.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: () =>
                                  setState(() => _items.removeAt(i)),
                            ),
                          ],
                        ),
                        if (prevResult != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Прошлая (${formatShortDate(prevResult.localDate)}): '
                            '${prevResult.compactText}',
                            style: tnum(
                              TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            _CompactStepper(
                              label: 'Подходы',
                              value: it.targetSets,
                              onChanged: (v) => setState(
                                () => it.targetSets = v.clamp(1, 20),
                              ),
                            ),
                            const SizedBox(width: 12),
                            _CompactStepper(
                              label: 'Цель ($unitLabel)',
                              value: it.targetRepsOrSec,
                              step: tracking == TrackingType.duration ? 5 : 1,
                              onChanged: (v) => setState(
                                () => it.targetRepsOrSec = v.clamp(1, 1800),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _CompactStepper extends StatelessWidget {
  const _CompactStepper({
    required this.label,
    required this.value,
    required this.onChanged,
    this.step = 1,
  });

  final String label;
  final int value;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$label: $value',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            InkWell(
              onTap: () => onChanged(value - step),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.remove, size: 16),
              ),
            ),
            InkWell(
              onTap: () => onChanged(value + step),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.add, size: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
