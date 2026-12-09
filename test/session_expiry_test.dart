import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meeting_assistant/core/network/api_exception.dart';
import 'package:meeting_assistant/core/storage/token_storage.dart';
import 'package:meeting_assistant/models/auth_token.dart';
import 'package:meeting_assistant/providers/auth_controller.dart';
import 'package:meeting_assistant/providers/service_providers.dart';
import 'package:meeting_assistant/providers/settings_controller.dart';
import 'package:meeting_assistant/services/http_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 記憶體版 TokenStorage(不碰 keychain)。
class _MemTokenStorage extends TokenStorage {
  _MemTokenStorage(this.token);
  AuthToken? token;
  @override
  Future<AuthToken?> read() async => token;
  @override
  Future<void> write(AuthToken t) async => token = t;
  @override
  Future<void> clear() async => token = null;
}

Future<ProviderContainer> _container(_MemTokenStorage storage) async {
  // 真 server 模式 + 需要登入:這才是會遇到憑證過期的情境。
  SharedPreferences.setMockInitialValues({
    'settings.use_mock': false,
    'settings.require_login': true,
    'settings.base_url': 'http://scribe.test',
  });
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(prefs),
    tokenStorageProvider.overrideWithValue(storage),
  ]);
  addTearDown(c.dispose);
  return c;
}

/// 讀 auth 狀態並等 restore 完成。
Future<AuthState> _restored(ProviderContainer c) async {
  c.listen(authControllerProvider, (_, _) {}); // 保持存活
  for (var i = 0; i < 20; i++) {
    final s = c.read(authControllerProvider);
    if (s.status != AuthStatus.unknown) return s;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  return c.read(authControllerProvider);
}

void main() {
  group('HttpBackend 回報 401', () {
    test('任何請求收到 401 都通知 onUnauthorized', () async {
      var calls = 0;
      final backend = HttpBackend(
        baseUrl: 'http://scribe.test',
        tokenStorage: _MemTokenStorage(const AuthToken(accessToken: 'x')),
        client: MockClient((_) async => http.Response('{"detail":"x"}', 401)),
        onUnauthorized: () => calls++,
      );
      await expectLater(backend.listMeetings(), throwsA(isA<ApiException>()));
      expect(calls, 1);
    });

    test('其他錯誤(500)不算登入失效', () async {
      var calls = 0;
      final backend = HttpBackend(
        baseUrl: 'http://scribe.test',
        tokenStorage: _MemTokenStorage(const AuthToken(accessToken: 'x')),
        client: MockClient((_) async => http.Response('oops', 500)),
        onUnauthorized: () => calls++,
      );
      await expectLater(backend.listMeetings(), throwsA(isA<ApiException>()));
      expect(calls, 0);
    });
  });

  group('憑證過期自動登出', () {
    test('App 一直開著,憑證到期時自動登出', () async {
      // 到期前 30 秒就視為過期(isExpired 的緩衝),所以這顆約 300ms 後失效。
      final storage = _MemTokenStorage(AuthToken(
        accessToken: 'x',
        expiresAt: DateTime.now()
            .add(const Duration(seconds: 30, milliseconds: 300)),
      ));
      final c = await _container(storage);
      expect((await _restored(c)).status, AuthStatus.authenticated);

      await Future<void>.delayed(const Duration(milliseconds: 600));

      final s = c.read(authControllerProvider);
      expect(s.status, AuthStatus.unauthenticated);
      expect(s.error, contains('重新登入'));
      expect(storage.token, isNull);
    });

    test('server 回 401(例如手機休眠讓計時器延後)也會登出', () async {
      final storage = _MemTokenStorage(AuthToken(
        accessToken: 'x',
        expiresAt: DateTime.now().add(const Duration(hours: 12)),
      ));
      final c = await _container(storage);
      expect((await _restored(c)).status, AuthStatus.authenticated);

      c.read(authControllerProvider.notifier).sessionExpired();
      await Future<void>.delayed(Duration.zero);

      final s = c.read(authControllerProvider);
      expect(s.status, AuthStatus.unauthenticated);
      expect(s.error, contains('重新登入'));
      expect(storage.token, isNull);
    });

    test('回到前景時檢查:已過期就登出,未過期維持登入', () async {
      final storage = _MemTokenStorage(AuthToken(
        accessToken: 'x',
        expiresAt: DateTime.now().add(const Duration(hours: 12)),
      ));
      final c = await _container(storage);
      await _restored(c);
      final auth = c.read(authControllerProvider.notifier);

      await auth.checkExpiry();
      expect(c.read(authControllerProvider).status, AuthStatus.authenticated);

      // 模擬手機休眠 12 小時後回來:token 已過期,但計時器還沒觸發。
      storage.token = AuthToken(
        accessToken: 'x',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      await auth.checkExpiry();
      expect(c.read(authControllerProvider).status, AuthStatus.unauthenticated);
    });

    test('登入失敗的 401 不會蓋掉登入頁的錯誤訊息', () async {
      final c = await _container(_MemTokenStorage(null));
      expect((await _restored(c)).status, AuthStatus.unauthenticated);

      c.read(authControllerProvider.notifier).sessionExpired();
      await Future<void>.delayed(Duration.zero);
      expect(c.read(authControllerProvider).error, isNull);
    });
  });
}
