import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_assistant/app.dart';
import 'package:meeting_assistant/core/storage/token_storage.dart';
import 'package:meeting_assistant/features/meetings/meeting_detail_screen.dart';
import 'package:meeting_assistant/models/auth_token.dart';
import 'package:meeting_assistant/providers/service_providers.dart';
import 'package:meeting_assistant/providers/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _AuthedTokenStorage extends TokenStorage {
  final _t = AuthToken(accessToken: 'x');
  @override
  Future<AuthToken?> read() async => _t;
  @override
  Future<void> write(AuthToken token) async {}
  @override
  Future<void> clear() async {}
}

/// Mock 後端每個請求約 350ms;多推幾次讓清單、摘要、逐字稿都載完。
Future<void> _load(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

Future<void> _pumpApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({'settings.use_mock': true});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(_AuthedTokenStorage()),
    ],
    child: const MeetingAssistantApp(),
  ));
  await _load(tester);
}

void main() {
  test('網址上的分頁名稱對應到詳情頁的分頁;看不懂的就開逐字稿', () {
    expect(MeetingTab.fromQuery('summary'), MeetingTab.summary);
    expect(MeetingTab.fromQuery('assistant'), MeetingTab.assistant);
    expect(MeetingTab.fromQuery(null), MeetingTab.transcript);
    expect(MeetingTab.fromQuery('???'), MeetingTab.transcript);
  });

  testWidgets('首頁「最近一場」:不用點進去就看到重點,按「摘要」直接開到摘要分頁',
      (tester) async {
    await _pumpApp(tester);

    expect(find.text('最近一場'), findsOneWidget);
    expect(find.textContaining('iOS 原型已完成需求'), findsOneWidget,
        reason: '卡片上直接列出討論重點');

    await tester.tap(find.text('摘要'));
    await _load(tester);
    expect(find.text('匯出摘要 .txt'), findsOneWidget);
    expect(find.text('匯出逐字稿 .txt'), findsNothing);
  });

  testWidgets('逐字稿上浮著的「問問這場會議」一點就切到助理分頁', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('逐字稿'));
    await _load(tester);

    await tester.tap(find.text('問問這場會議…'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('詢問這場會議'), findsOneWidget);
  });
}
