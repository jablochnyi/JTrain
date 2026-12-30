enum TrackingType {
  weightReps('weight_reps'),
  bodyweightReps('bodyweight_reps'),
  duration('duration');

  const TrackingType(this.dbValue);
  final String dbValue;

  String get labelRu => switch (this) {
        TrackingType.weightReps => 'Вес + повторения',
        TrackingType.bodyweightReps => 'Свой вес (повторения)',
        TrackingType.duration => 'На время (сек)',
      };

  static TrackingType fromDb(String value) => TrackingType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => TrackingType.weightReps,
      );
}

enum LoadMode {
  single('single'),
  perHandPair('per_hand_pair');

  const LoadMode(this.dbValue);
  final String dbValue;

  String get labelRu => switch (this) {
        LoadMode.single => 'Общий вес / один снаряд',
        LoadMode.perHandPair => 'Гантели (вес одной)',
      };

  static LoadMode fromDb(String value) => LoadMode.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => LoadMode.single,
      );
}

enum ScheduleType {
  oneOff('one_off'),
  weekly('weekly');

  const ScheduleType(this.dbValue);
  final String dbValue;

  static ScheduleType fromDb(String value) => ScheduleType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => ScheduleType.oneOff,
      );
}

enum ExceptionAction {
  skip('skip'),
  rescheduled('rescheduled');

  const ExceptionAction(this.dbValue);
  final String dbValue;

  static ExceptionAction fromDb(String value) =>
      ExceptionAction.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => ExceptionAction.skip,
      );
}

enum SessionStatus {
  inProgress('in_progress'),
  completed('completed'),
  cancelled('cancelled');

  const SessionStatus(this.dbValue);
  final String dbValue;

  String get labelRu => switch (this) {
        SessionStatus.inProgress => 'В процессе',
        SessionStatus.completed => 'Завершена',
        SessionStatus.cancelled => 'Отменена',
      };

  static SessionStatus fromDb(String value) => SessionStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => SessionStatus.completed,
      );
}

enum StatsPeriod {
  day('День'),
  week('Неделя'),
  month('Месяц');

  const StatsPeriod(this.labelRu);
  final String labelRu;
}

enum ImportStrategy {
  merge,
  replaceAll,
}

abstract final class AppSettingKeys {
  static const String countPerHandPairX2 = 'count_per_hand_pair_x2';
  static const String forgottenSessionThresholdHours =
      'forgotten_session_threshold_hours';
}
