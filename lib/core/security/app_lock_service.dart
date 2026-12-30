import 'package:local_auth/local_auth.dart';

class AppLockResult {
  const AppLockResult({required this.authenticated, this.message});
  final bool authenticated;
  final String? message;
}

class AppLockService {
  AppLockService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<AppLockResult> authenticate({
    String localizedReason = 'Подтвердите личность для доступа к JTrain',
  }) async {
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) {
        return const AppLockResult(
          authenticated: false,
          message:
              'На устройстве не настроены биометрия или системный код блокировки.',
        );
      }

      final ok = await _auth.authenticate(
        localizedReason: localizedReason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
      if (ok) {
        return const AppLockResult(authenticated: true);
      }
      return const AppLockResult(
        authenticated: false,
        message: 'Аутентификация отменена.',
      );
    } on LocalAuthException catch (e) {
      return AppLockResult(
        authenticated: false,
        message: _mapException(e),
      );
    } catch (e) {
      return AppLockResult(
        authenticated: false,
        message: 'Ошибка аутентификации: $e',
      );
    }
  }

  String _mapException(LocalAuthException e) {
    return switch (e.code) {
      LocalAuthExceptionCode.noBiometricHardware ||
      LocalAuthExceptionCode.noBiometricsEnrolled ||
      LocalAuthExceptionCode.noCredentialsSet =>
        'На устройстве не настроены биометрия или системный PIN/пароль.',
      LocalAuthExceptionCode.temporaryLockout =>
        'Слишком много попыток. Повторите позже.',
      LocalAuthExceptionCode.biometricLockout =>
        'Биометрия временно заблокирована. Используйте системный PIN/пароль.',
      LocalAuthExceptionCode.userCanceled ||
      LocalAuthExceptionCode.systemCanceled =>
        'Проверка отменена.',
      _ => e.description ?? 'Не удалось подтвердить личность.',
    };
  }
}
