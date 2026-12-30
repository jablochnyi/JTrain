int nowUtcMs() => DateTime.now().toUtc().millisecondsSinceEpoch;

String formatLocalDate(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

DateTime parseLocalDate(String ymd) {
  final parts = ymd.split('-');
  if (parts.length != 3) {
    throw FormatException('Invalid local_date format: $ymd');
  }
  return DateTime(
    int.parse(parts[0]),
    int.parse(parts[1]),
    int.parse(parts[2]),
  );
}

String todayLocalDate() => formatLocalDate(DateTime.now());

String formatDisplayDate(String ymd) {
  final d = parseLocalDate(ymd);
  final day = d.day.toString().padLeft(2, '0');
  final mon = d.month.toString().padLeft(2, '0');
  return '$day.$mon.${d.year}';
}

String formatShortDate(String ymd) {
  final d = parseLocalDate(ymd);
  final day = d.day.toString().padLeft(2, '0');
  final mon = d.month.toString().padLeft(2, '0');
  return '$day.$mon';
}

String formatTimeFromUtcMs(int utcMs) {
  final local = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

String formatDateTimeFromUtcMs(int utcMs) {
  final local = DateTime.fromMillisecondsSinceEpoch(utcMs, isUtc: true).toLocal();
  final d = local.day.toString().padLeft(2, '0');
  final mon = local.month.toString().padLeft(2, '0');
  final h = local.hour.toString().padLeft(2, '0');
  final m = local.minute.toString().padLeft(2, '0');
  return '$d.$mon.${local.year} $h:$m';
}

String formatDurationSec(int? totalSec) {
  if (totalSec == null || totalSec < 0) return '—';
  final hours = totalSec ~/ 3600;
  final minutes = (totalSec % 3600) ~/ 60;
  final seconds = totalSec % 60;
  if (hours > 0) {
    return '$hoursч ${minutes.toString().padLeft(2, '0')}м';
  }
  if (minutes > 0) {
    return '$minutesм ${seconds.toString().padLeft(2, '0')}с';
  }
  return '$secondsс';
}

String formatDurationClock(int totalSec) {
  final safe = totalSec < 0 ? 0 : totalSec;
  final hours = safe ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  final seconds = safe % 60;
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

String formatWeightKg(double? weight) {
  if (weight == null) return '—';
  if (weight == weight.roundToDouble()) {
    return '${weight.toInt()} кг';
  }
  return '${weight.toStringAsFixed(1)} кг';
}

String formatNumber(double value, {int decimals = 0}) {
  if (decimals == 0 || value == value.roundToDouble()) {
    return value.round().toString();
  }
  return value.toStringAsFixed(decimals);
}

/// Bitmask helper for Dart DateTime.weekday (1=Mon .. 7=Sun).
int weekdayToBit(int weekday) => 1 << (weekday - 1);

bool maskIncludesWeekday(int mask, int weekday) =>
    (mask & weekdayToBit(weekday)) != 0;

int toggleWeekdayBit(int mask, int weekday) => mask ^ weekdayToBit(weekday);

const List<String> weekdayShortRu = [
  'Пн',
  'Вт',
  'Ср',
  'Чт',
  'Пт',
  'Сб',
  'Вс',
];

const List<String> monthNamesRu = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];

String formatWeekdayMask(int mask) {
  final parts = <String>[];
  for (var i = 1; i <= 7; i++) {
    if (maskIncludesWeekday(mask, i)) {
      parts.add(weekdayShortRu[i - 1]);
    }
  }
  return parts.isEmpty ? 'Не выбрано' : parts.join(', ');
}

DateTime startOfWeek(DateTime d) {
  final dateOnly = DateTime(d.year, d.month, d.day);
  return dateOnly.subtract(Duration(days: dateOnly.weekday - 1));
}

DateTime endOfWeek(DateTime d) => startOfWeek(d).add(const Duration(days: 6));

DateTime startOfMonth(DateTime d) => DateTime(d.year, d.month, 1);

DateTime endOfMonth(DateTime d) => DateTime(d.year, d.month + 1, 0);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
