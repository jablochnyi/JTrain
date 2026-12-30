<p align="center">
  <img src="assets/icon/app_icon.png" width="120" height="120" alt="JTrain logo" />
</p>

<h1 align="center">JTrain</h1>

<p align="center">
  Минималистичное <strong>offline-first</strong> мобильное приложение для учёта и анализа прогресса в тренажёрном зале (Android + iOS).
</p>

---

## Возможности

- **Справочник упражнений:** предустановленная база + создание, редактирование и архивирование своих упражнений (`weight_reps`, `bodyweight_reps`, `duration`).
- **Планы тренировок и расписание:** конструктор планов, дублирование/архивирование, разовые и еженедельные правила (`one_off` / `weekly`), пропуск и перенос конкретных дат.
- **Активная тренировка:** расчёт длительности по меткам времени (`started_at_utc` / `ended_at_utc`), обработка «забытых» сессий (порог по умолчанию 12 ч), добавление/удаление упражнений «на лету», компактный ввод подходов и **подсказка результатов прошлой тренировки прямо под каждым упражнением**.
- **Календарь и вес тела:** месячный/недельный монохромный календарь с маркерами разной формы (план, выполненная тренировка, замер веса), привязка к `local_date`.
- **История и повтор:** фильтры по датам, группе мышц и плану, детали сессии, ручная правка времени окончания и быстрый повтор тренировки.
- **Статистика и сравнение прогресса:** сводка за день/неделю/месяц, график тоннажа, сравнение планов с прошлым периодом и **поэлементное сравнение двух конкретных тренировок по каждому упражнению** (максимальный вес, объём, повторения, время, дельта).
- **Монохромный дизайн:** светлая и тёмная темы, плоские карточки с границами `1px`, табличные цифры (`tnum`), русская локализация.

## Безопасность и приватность

- **Offline-first:** без обязательного бэкенда, аккаунтов и облачной синхронизации.
- **Шифрование локальной БД:** `SQLite3MultipleCiphers` (256-bit ключ в iOS Keychain / Android Keystore через `flutter_secure_storage`, `KeychainAccessibility.first_unlock_this_device`, `resetOnError: false`).
- **Политика бэкапа ОС:** на Android отключён Auto Backup (`allowBackup="false"`, `dataExtractionRules`), чтобы не возникало рассинхронизации БД и ключа.
- **Восстановление доступа:** при потере/недоступности ключа открывается экран восстановления (импорт зашифрованного JSON-бэкапа или создание новой пустой БД).
- **Блокировка входа:** опциональная биометрия / системный PIN (`local_auth`).
- **Защита экрана:** опциональное скрытие от скриншотов и записи (Android `FLAG_SECURE`, iOS privacy overlay при уходе в фон и записи экрана).
- **Резервное копирование:**
  - JSON-бэкап с опциональным шифрованием паролем (`PBKDF2-HMAC-SHA256` + `AES-256-GCM`), импорт со стратегией слияния по `updated_at_utc` или полной заменой;
  - CSV-экспорт тренировок и веса тела с предупреждением об открытом формате.

## Технологический стек

- **Flutter / Dart** (единая кодовая база Android + iOS)
- **Riverpod** — управление состоянием
- **Drift + `sqlite3` (`sqlite3mc` build hook)** — типизированная локальная БД и шифрование
- **`flutter_secure_storage`** — хранение ключа шифрования
- **`local_auth`** — биометрия и системный код блокировки
- **`fl_chart`** — графики тоннажа
- **`cryptography`** — шифрование JSON-бэкапов
- **`shared_preferences`** — pre-DB настройки интерфейса и безопасности
- **`csv`**, **`share_plus`**, **`file_picker`** — экспорт и импорт

## Структура проекта

```text
lib/
├── main.dart, app.dart        # Точка входа, локализация, темы, lock/recovery gate
├── core/
│   ├── constants/             # Enum-ы и ключи настроек
│   ├── database/              # Таблицы Drift, миграции, сид, bootstrap шифрованной БД
│   ├── prefs/                 # Pre-DB настройки (тема, блокировка, защита экрана)
│   ├── security/              # KeyStore, AppLock, ScreenCapture, BackupCrypto
│   ├── theme/                 # Монохромная тема (светлая/тёмная)
│   └── utils/                 # Работа с датами (local_date), форматирование, UUID
├── domain/                    # Чистая бизнес-логика (расчёт объёма, сравнения, расписание)
├── data/
│   ├── repositories/          # Репозиторий тренировок и сервис JSON/CSV бэкапа
│   └── providers/             # Riverpod-провайдеры
└── features/                  # Экраны: calendar, plans, workout, history, stats, settings, lock, recovery, shell
```

## Запуск, тесты и сборка

```bash
# Установка зависимостей
flutter pub get

# Генерация кода Drift (при изменении схемы БД)
dart run build_runner build

# Анализ и тесты
flutter analyze
flutter test
```

### Android (Release APK)

```bash
flutter build apk --release --obfuscate --split-debug-info=build/symbols
```

Готовый APK появится в `build/app/outputs/flutter-apk/app-release.apk`.

### iOS (macOS + Xcode)

```bash
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

В Xcode укажите свою команду (**Signing & Capabilities → Team**) и уникальный **Bundle Identifier**, затем:

```bash
# Запуск на подключённом iPhone
flutter run --release

# Или сборка IPA (требуется Apple Developer Account)
flutter build ipa --release --obfuscate --split-debug-info=build/symbols
```
