import '../constants/enums.dart';

class BuiltinMuscleGroup {
  const BuiltinMuscleGroup(this.id, this.name, this.sortOrder);
  final String id;
  final String name;
  final int sortOrder;
}

class BuiltinExercise {
  const BuiltinExercise({
    required this.id,
    required this.name,
    required this.muscleGroupId,
    required this.trackingType,
    this.loadMode = LoadMode.single,
  });

  final String id;
  final String name;
  final String muscleGroupId;
  final TrackingType trackingType;
  final LoadMode loadMode;
}

const List<BuiltinMuscleGroup> builtinMuscleGroups = [
  BuiltinMuscleGroup('00000000-0000-4000-8000-000000000001', 'Грудь', 1),
  BuiltinMuscleGroup('00000000-0000-4000-8000-000000000002', 'Спина', 2),
  BuiltinMuscleGroup('00000000-0000-4000-8000-000000000003', 'Ноги', 3),
  BuiltinMuscleGroup('00000000-0000-4000-8000-000000000004', 'Плечи', 4),
  BuiltinMuscleGroup('00000000-0000-4000-8000-000000000005', 'Руки', 5),
  BuiltinMuscleGroup('00000000-0000-4000-8000-000000000006', 'Корпус', 6),
];

const List<BuiltinExercise> builtinExercises = [
  // Грудь
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000001',
    name: 'Жим штанги лёжа',
    muscleGroupId: '00000000-0000-4000-8000-000000000001',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.single,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000002',
    name: 'Жим гантелей на наклонной скамье',
    muscleGroupId: '00000000-0000-4000-8000-000000000001',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.perHandPair,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000003',
    name: 'Отжимания от пола',
    muscleGroupId: '00000000-0000-4000-8000-000000000001',
    trackingType: TrackingType.bodyweightReps,
  ),
  // Спина
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000004',
    name: 'Становая тяга',
    muscleGroupId: '00000000-0000-4000-8000-000000000002',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.single,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000005',
    name: 'Тяга верхнего блока',
    muscleGroupId: '00000000-0000-4000-8000-000000000002',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.single,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000006',
    name: 'Тяга штанги в наклоне',
    muscleGroupId: '00000000-0000-4000-8000-000000000002',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.single,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000007',
    name: 'Подтягивания',
    muscleGroupId: '00000000-0000-4000-8000-000000000002',
    trackingType: TrackingType.bodyweightReps,
  ),
  // Ноги
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000008',
    name: 'Приседания со штангой',
    muscleGroupId: '00000000-0000-4000-8000-000000000003',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.single,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000009',
    name: 'Жим ногами',
    muscleGroupId: '00000000-0000-4000-8000-000000000003',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.single,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000010',
    name: 'Выпады с гантелями',
    muscleGroupId: '00000000-0000-4000-8000-000000000003',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.perHandPair,
  ),
  // Плечи
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000011',
    name: 'Жим гантелей сидя',
    muscleGroupId: '00000000-0000-4000-8000-000000000004',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.perHandPair,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000012',
    name: 'Махи гантелями в стороны',
    muscleGroupId: '00000000-0000-4000-8000-000000000004',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.perHandPair,
  ),
  // Руки
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000013',
    name: 'Подъём гантелей на бицепс',
    muscleGroupId: '00000000-0000-4000-8000-000000000005',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.perHandPair,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000014',
    name: 'Разгибания на трицепс на блоке',
    muscleGroupId: '00000000-0000-4000-8000-000000000005',
    trackingType: TrackingType.weightReps,
    loadMode: LoadMode.single,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000015',
    name: 'Отжимания на брусьях',
    muscleGroupId: '00000000-0000-4000-8000-000000000005',
    trackingType: TrackingType.bodyweightReps,
  ),
  // Корпус
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000016',
    name: 'Планка',
    muscleGroupId: '00000000-0000-4000-8000-000000000006',
    trackingType: TrackingType.duration,
  ),
  BuiltinExercise(
    id: '10000000-0000-4000-8000-000000000017',
    name: 'Скручивания',
    muscleGroupId: '00000000-0000-4000-8000-000000000006',
    trackingType: TrackingType.bodyweightReps,
  ),
];
