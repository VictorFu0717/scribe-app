import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meeting_assistant/core/network/api_exception.dart';
import 'package:meeting_assistant/core/storage/token_storage.dart';
import 'package:meeting_assistant/features/settings/hotwords_screen.dart';
import 'package:meeting_assistant/models/auth_token.dart';
import 'package:meeting_assistant/models/meeting.dart';
import 'package:meeting_assistant/models/transcription_config.dart';
import 'package:meeting_assistant/providers/hotwords_controller.dart';
import 'package:meeting_assistant/providers/meetings_controller.dart';
import 'package:meeting_assistant/providers/service_providers.dart';
import 'package:meeting_assistant/providers/settings_controller.dart';
import 'package:meeting_assistant/services/backend.dart';
import 'package:meeting_assistant/services/hotwords.dart';
import 'package:meeting_assistant/services/http_backend.dart';
import 'package:meeting_assistant/services/mock_backend.dart';
import 'package:meeting_assistant/services/speaker_name_store.dart';
import 'package:meeting_assistant/widgets/meeting_hotwords_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTokenStorage extends TokenStorage {
  @override
  Future<AuthToken?> read() async => null;
  @override
  Future<void> write(AuthToken token) async {}
  @override
  Future<void> clear() async {}
}

/// 不用 MockBackend 的延遲(testWidgets 的 fake async 裡會卡住),並記下送出了什麼。
class _HotwordBackend extends MockBackend {
  _HotwordBackend({this.failSave = false});
  final bool failSave;

  List<String> mine = const [];
  final savedMine = <List<String>>[];
  final patchedHotwords = <List<String>?>[];
  final uploads = <String>[];

  Meeting meeting = Meeting(
    id: 'm1',
    title: '產品週會',
    createdAt: DateTime(2026, 12, 10),
  );
  List<Meeting> others = const [];

  @override
  Future<List<String>> getMyHotwords() async => mine;

  @override
  Future<List<String>> setMyHotwords(List<String> hotwords) async {
    savedMine.add(hotwords);
    if (failSave) throw ApiException('網路連線失敗', statusCode: null);
    return mine = hotwords;
  }

  @override
  Future<Meeting> getMeeting(String id) async => meeting;

  @override
  Future<List<Meeting>> listMeetings({List<String>? tags}) async =>
      [meeting, ...others];

  @override
  Future<Meeting> updateMeeting(String id,
      {String? title, List<String>? tags, List<String>? hotwords}) async {
    patchedHotwords.add(hotwords);
    return meeting = meeting.copyWith(hotwords: hotwords);
  }

  @override
  Future<Meeting> uploadAudio(String meetingId, String filePath,
      {required TranscriptionConfig config,
      UploadProgressCallback? onProgress}) async {
    uploads.add(filePath);
    return meeting = meeting.copyWith(status: MeetingStatus.transcribing);
  }
}

/// 不能用 pumpAndSettle:存檔中、上傳中都有無限動畫。
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<SharedPreferences> _prefs([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  group('整理熱詞(與 server 規則一致)', () {
    test('一次貼上多個:頓號、逗號、分號、換行都能分,重複的(不分大小寫)只留第一個', () {
      expect(splitHotwords('鵬程專案、林昱廷,  衛福部\n\n鵬程專案;ABC；abc，社家署'),
          ['鵬程專案', '林昱廷', '衛福部', 'ABC', '社家署']);
    });

    test('單一個詞超過 40 字截斷,最多 200 個', () {
      expect(normalizeHotwords(['字' * 60]).single.length, kHotwordMaxLength);
      expect(normalizeHotwords([for (var i = 0; i < 250; i++) 'w$i']),
          hasLength(kHotwordMaxCount));
      expect(splitHotwords([for (var i = 0; i < 250; i++) 'w$i'].join('\n'),
              max: 1 << 30),
          hasLength(250),
          reason: '批次編輯要能數出超過了多少');
    });

    test('會議資料帶出本場熱詞;舊 server 沒有這個欄位時當成沒有', () {
      final m = Meeting.fromJson({
        'id': 'm1',
        'title': 't',
        'created_at': '2026-12-10T10:00:00',
        'hotwords': ['鵬程專案', ''],
      });
      expect(m.hotwords, ['鵬程專案']);
      expect(Meeting.fromJson({'id': 'm2', 'title': 't'}).hotwords, isEmpty);
    });
  });

  group('server API', () {
    late List<http.Request> sent;
    late HttpBackend backend;

    setUp(() {
      sent = [];
      backend = HttpBackend(
        baseUrl: 'http://scribe.local:8005',
        tokenStorage: _FakeTokenStorage(),
        client: MockClient((req) async {
          sent.add(req);
          final body = switch (req.url.path) {
            '/auth/me' => {'id': 'u1', 'username': 'victor', 'hotwords': ['衛福部']},
            '/auth/me/hotwords' => jsonDecode(req.body),
            _ => {'id': 'm1', 'title': 't', 'hotwords': ['鵬程專案']},
          };
          return http.Response(jsonEncode(body), 200,
              headers: {'content-type': 'application/json; charset=utf-8'});
        }),
      );
    });

    test('開始錄音建會議時帶本場熱詞;沒有就不帶這個欄位', () async {
      await backend.createMeeting(title: 't', hotwords: ['鵬程專案']);
      await backend.createMeeting(title: 't', hotwords: const []);
      expect(jsonDecode(sent[0].body)['hotwords'], ['鵬程專案']);
      expect((jsonDecode(sent[1].body) as Map).containsKey('hotwords'), isFalse);
    });

    test('改本場熱詞:PATCH 只帶熱詞;清空送空陣列', () async {
      final m = await backend.updateMeeting('m1', hotwords: const []);
      expect(sent.single.method, 'PATCH');
      expect(jsonDecode(sent.single.body), {'hotwords': []});
      expect(m.hotwords, ['鵬程專案']);
    });

    test('通用熱詞:讀 GET /auth/me,存 PUT /auth/me/hotwords', () async {
      expect(await backend.getMyHotwords(), ['衛福部']);
      expect(await backend.setMyHotwords(['社家署', '心口司']), ['社家署', '心口司']);
      expect(sent.last.method, 'PUT');
      expect(sent.last.url.path, '/auth/me/hotwords');
    });
  });

  group('建議候選詞', () {
    test('以前改過的說話者名字:去重,沒改過的預設標籤不算', () async {
      final store = SpeakerNameStore(await _prefs({
        'speaker_prefs.m1':
            '{"names":{"說話者 1":"林昱廷","說話者 2":"說話者 2"},"assignments":{}}',
        'speaker_prefs.m2':
            '{"names":{"說話者 1":" 林昱廷 ","custom:1":"王大明"},"assignments":{}}',
        'transcript_edits.m1': '{}',
      }));
      expect(store.allNames().toSet(), {'林昱廷', '王大明'});
    });

    test('其他會議用過的熱詞(用得多的在前)+ 說話者名字(已在熱詞裡的不重複)', () async {
      final backend = _HotwordBackend()
        ..meeting = Meeting(
            id: 'm1',
            title: 'a',
            createdAt: DateTime(2026, 12, 10),
            hotwords: const ['衛福部', '鵬程專案'])
        ..others = [
          Meeting(
              id: 'm2',
              title: 'b',
              createdAt: DateTime(2026, 12, 9),
              hotwords: const ['鵬程專案']),
        ];
      final c = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(await _prefs({
          'speaker_prefs.m1':
              '{"names":{"說話者 1":"林昱廷","說話者 2":"鵬程專案"},"assignments":{}}',
        })),
        backendProvider.overrideWithValue(backend),
      ]);
      addTearDown(c.dispose);
      await c.read(meetingsListProvider.future);

      final s = c.read(hotwordSuggestionsProvider);
      expect([for (final x in s) x.word], ['鵬程專案', '衛福部', '林昱廷']);
      expect(s.first.meetings, 2);
      expect(s.last.isSpeaker, isTrue);
    });
  });

  group('設定 → 熱詞', () {
    Future<_HotwordBackend> pump(WidgetTester tester,
        {bool failSave = false}) async {
      final backend = _HotwordBackend(failSave: failSave)..mine = ['衛福部'];
      final prefs = await _prefs();
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          backendProvider.overrideWithValue(backend),
        ],
        child: const MaterialApp(home: HotwordsScreen()),
      ));
      await _settle(tester);
      return backend;
    }

    testWidgets('批次編輯:一次貼上整份名單,整理後存成通用熱詞', (tester) async {
      final backend = await pump(tester);
      expect(find.text('衛福部'), findsOneWidget);
      expect(find.text('1/200'), findsOneWidget);

      await tester.tap(find.text('批次編輯'));
      await _settle(tester);
      await tester.enterText(
          find.byType(TextField), '衛福部\n社家署、心口司\n\n社家署');
      await tester.pump();
      expect(find.text('3/200'), findsOneWidget);

      await tester.tap(find.text('儲存'));
      await _settle(tester);
      expect(backend.savedMine.single, ['衛福部', '社家署', '心口司']);
      expect(find.text('心口司'), findsOneWidget, reason: '存好回到標籤樣式');
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('存檔失敗:說明原因,留在批次編輯不弄丟剛打的字', (tester) async {
      await pump(tester, failSave: true);
      await tester.tap(find.text('批次編輯'));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), '衛福部\n社家署');
      await tester.tap(find.text('儲存'));
      await _settle(tester);

      expect(find.text('網路連線失敗'), findsOneWidget);
      expect(find.widgetWithText(TextField, '衛福部\n社家署'), findsOneWidget);
    });
  });

  group('會議詳情的本場熱詞', () {
    Future<(_HotwordBackend, SharedPreferences)> pump(WidgetTester tester,
        {String? audioPath = '/docs/rec_m1.wav'}) async {
      final backend = _HotwordBackend()
        ..mine = ['衛福部']
        ..others = [
          Meeting(
              id: 'm0',
              title: '上週週會',
              createdAt: DateTime(2026, 12, 3),
              // 衛福部也是通用熱詞:已經會套用,不該再被建議
              hotwords: const ['鵬程專案', '衛福部']),
        ];
      final prefs = await _prefs({
        'transcript_edits.m1': '{"ms:0":{"text":"改過","original":"原文"}}',
        'speaker_prefs.m1': '{"names":{"說話者 1":"小明"},"assignments":{}}',
      });
      await tester.pumpWidget(ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          backendProvider.overrideWithValue(backend),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) =>
                  ref.watch(meetingProvider('m1')).maybeWhen(
                        data: (m) =>
                            MeetingHotwordsRow(meeting: m, audioPath: audioPath),
                        orElse: () => const SizedBox(),
                      ),
            ),
          ),
        ),
      ));
      await _settle(tester);
      return (backend, prefs);
    }

    testWidgets('錄完補熱詞:可從別場用過的挑,存回 server 並提醒要重新轉錄', (tester) async {
      final (backend, _) = await pump(tester);
      await tester.tap(find.text('加本場熱詞'));
      await _settle(tester);
      expect(find.text('衛福部'), findsNothing, reason: '通用熱詞已經會套用,不必再建議');

      await tester.tap(find.text('鵬程專案'));
      await _settle(tester);
      expect(backend.patchedHotwords.single, ['鵬程專案']);
      expect(find.text('鵬程專案'), findsOneWidget);
      expect(find.textContaining('請按「重新轉錄」'), findsOneWidget);
    });

    testWidgets('重新轉錄:先警告,確定後上傳手機上的錄音,並清掉對不上的本機修訂', (tester) async {
      final (backend, prefs) = await pump(tester);
      await tester.tap(find.widgetWithText(TextButton, '重新轉錄'));
      await _settle(tester);
      expect(find.textContaining('手動改過的錯字、說話者名字都會不見'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, '重新轉錄'));
      await _settle(tester);
      expect(backend.uploads, ['/docs/rec_m1.wav']);
      expect(prefs.getString('transcript_edits.m1'), isNull);
      expect(prefs.getString('speaker_prefs.m1'), isNull);
      expect(find.textContaining('已送出重新轉錄'), findsOneWidget);
    });

    testWidgets('取消就什麼都不做', (tester) async {
      final (backend, prefs) = await pump(tester);
      await tester.tap(find.widgetWithText(TextButton, '重新轉錄'));
      await _settle(tester);
      await tester.tap(find.text('取消'));
      await _settle(tester);
      expect(backend.uploads, isEmpty);
      expect(prefs.getString('speaker_prefs.m1'), isNotNull);
    });

    testWidgets('手機上沒有錄音檔就不提供重新轉錄', (tester) async {
      await pump(tester, audioPath: null);
      expect(find.widgetWithText(TextButton, '重新轉錄'), findsNothing);
    });
  });
}
