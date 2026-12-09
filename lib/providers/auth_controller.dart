import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../models/auth_token.dart';
import '../services/backend.dart';
import 'service_providers.dart';
import 'settings_controller.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

class AuthState {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.token,
    this.loading = false,
    this.error,
  });

  final AuthStatus status;
  final AuthToken? token;
  final bool loading;
  final String? error;

  bool get isAuthenticated => status == AuthStatus.authenticated;

  AuthState copyWith({
    AuthStatus? status,
    AuthToken? token,
    bool? loading,
    String? error,
    bool clearError = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      token: token ?? this.token,
      loading: loading ?? this.loading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

class AuthController extends Notifier<AuthState> {
  /// 憑證到期時自動登出。
  ///
  /// 先前只在 App 啟動時檢查是否過期 —— Android 常把 App 留在背景好幾天不殺,
  /// 超過 12 小時後畫面仍是登入狀態,但每個請求都被 server 拒絕。
  Timer? _expiryTimer;

  static const _expiredMessage = '登入已過期,請重新登入。';

  @override
  AuthState build() {
    ref.onDispose(() => _expiryTimer?.cancel());
    // dev:關閉「需要登入」時直接視為已登入(適用尚未做 auth 的後端)。
    final requireLogin =
        ref.watch(settingsProvider.select((s) => s.requireLogin));
    if (!requireLogin) {
      return const AuthState(
        status: AuthStatus.authenticated,
        token: AuthToken(accessToken: 'dev-no-login'),
      );
    }
    _restore();
    return const AuthState();
  }

  Future<void> _restore() async {
    final token = await ref.read(tokenStorageProvider).read();
    if (token != null && !token.isExpired) {
      _signedIn(token);
    } else {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<bool> login({
    required String username,
    required String password,
  }) =>
      _authenticate('登入', (b) => b.login(username: username, password: password));

  Future<bool> register({
    required String username,
    required String password,
  }) =>
      _authenticate(
          '註冊', (b) => b.register(username: username, password: password));

  /// 共用:呼叫後端登入/註冊 → 存 token → 標記已登入(JWT 之後靠 [_restore] 自動登入)。
  Future<bool> _authenticate(
      String action, Future<AuthToken> Function(Backend) call) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final token = await call(ref.read(backendProvider));
      // mock 後端不會經過 TokenStorage,補寫一次以利 restore。
      await ref.read(tokenStorageProvider).write(token);
      _signedIn(token);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(loading: false, error: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(loading: false, error: '$action失敗:$e');
      return false;
    }
  }

  Future<void> logout() async {
    _expiryTimer?.cancel();
    await ref.read(tokenStorageProvider).clear();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// 標記已登入,並排定到期時自動登出。
  void _signedIn(AuthToken token) {
    state = AuthState(status: AuthStatus.authenticated, token: token);
    _expiryTimer?.cancel();
    final exp = token.expiresAt;
    if (exp == null) return; // 沒給期限(或略過登入)就只靠 server 的 401
    // 與 isExpired 同樣提早 30 秒,免得卡在「快過期」時送出的請求被拒。
    final wait = exp
        .subtract(const Duration(seconds: 30))
        .difference(DateTime.now());
    _expiryTimer = Timer(wait.isNegative ? Duration.zero : wait, sessionExpired);
  }

  /// 憑證已失效:登出並在登入頁說明原因。
  ///
  /// 由到期計時器、回到前景的檢查([checkExpiry])與 server 的 401 呼叫。
  /// 未登入時不做事 —— 登入頁本身打錯密碼也會收到 401,不能蓋掉那個錯誤訊息。
  Future<void> sessionExpired() async {
    if (state.status != AuthStatus.authenticated) return;
    // 略過登入(dev)時沒有憑證可言,server 回 401 是設定問題,登出也無濟於事。
    if (!ref.read(settingsProvider).requireLogin) return;
    _expiryTimer?.cancel();
    await ref.read(tokenStorageProvider).clear();
    state = const AuthState(
      status: AuthStatus.unauthenticated,
      error: _expiredMessage,
    );
  }

  /// App 回到前景時呼叫:手機休眠期間計時器不會走,醒來時要用實際時間再判斷一次。
  Future<void> checkExpiry() async {
    if (state.status != AuthStatus.authenticated) return;
    final token = await ref.read(tokenStorageProvider).read();
    if (token == null || token.isExpired) await sessionExpired();
  }
}
