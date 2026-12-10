import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_assistant/core/network/api_exception.dart';
import 'package:meeting_assistant/models/meeting.dart';
import 'package:meeting_assistant/providers/meetings_controller.dart';
import 'package:meeting_assistant/providers/service_providers.dart';
import 'package:meeting_assistant/providers/settings_controller.dart';
import 'package:meeting_assistant/services/mock_backend.dart';
import 'package:meeting_assistant/widgets/meeting_title_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 一場已經轉好逐字稿的會議;記錄 PATCH 收到的標題。不用 MockBackend 的延遲,
/// 在 testWidgets 的 fake async 裡才不會卡住。
class _TitleBackend extends MockBackend {
  _TitleBackend({this.fail = false});
  final bool fail;

  Meeting meeting = Meeting(
    id: 'm1',
    title: '未命名會議',
    createdAt: DateTime(2026, 12, 9),
  );
  final patched = <String?>[];
  int listCalls = 0;

  @override
  Future<Meeting> getMeeting(String id) async => meeting;

  @override
  Future<List<Meeting>> listMeetings({List<String>? tags}) async {
    listCalls++;
    return [meeting];
  }

  @override
  Future<Meeting> updateMeeting(String id,
      {String? title, List<String>? tags, List<String>? hotwords}) async {
    patched.add(title);
    if (fail) throw ApiException('網路連線失敗', statusCode: null);
    meeting = Meeting(id: id, title: title!, createdAt: meeting.createdAt);
    return meeting;
  }
}

/// 與會議詳情頁相同:標題跟著 meetingProvider 走,底下還有會議清單在看。
Future<void> _pump(WidgetTester tester, _TitleBackend backend) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      backendProvider.overrideWithValue(backend),
    ],
    child: MaterialApp(
      home: Consumer(builder: (context, ref, _) {
        ref.watch(meetingsListProvider);
        return Scaffold(
          appBar: AppBar(
            title: ref.watch(meetingProvider('m1')).maybeWhen(
                  data: (m) => MeetingTitleButton(meeting: m),
                  orElse: () => const Text('會議'),
                ),
          ),
        );
      }),
    ),
  ));
  await _settle(tester);
}

/// 不能用 pumpAndSettle:存檔中的轉圈是無限動畫。
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder get _saveButton => find.widgetWithText(FilledButton, '儲存');

void main() {
  testWidgets('轉好逐字稿的會議也能改名:點標題 → 輸入 → 儲存,標題與清單都換成新的',
      (tester) async {
    final backend = _TitleBackend();
    await _pump(tester, backend);
    final listCallsBefore = backend.listCalls;

    await tester.tap(find.text('未命名會議'));
    await _settle(tester);
    expect(find.text('重新命名'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '  Q4 產品規劃會議 ');
    await tester.tap(_saveButton);
    await _settle(tester);

    expect(backend.patched, ['Q4 產品規劃會議'], reason: '前後空白要去掉');
    expect(find.text('Q4 產品規劃會議'), findsOneWidget);
    expect(find.text('未命名會議'), findsNothing);
    expect(backend.listCalls, greaterThan(listCallsBefore),
        reason: '回到清單時要看到新名字');
  });

  testWidgets('名稱清空就不能儲存', (tester) async {
    await _pump(tester, _TitleBackend());
    await tester.tap(find.text('未命名會議'));
    await _settle(tester);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<FilledButton>(_saveButton).onPressed, isNull);
  });

  testWidgets('沒改就按儲存,不打 server', (tester) async {
    final backend = _TitleBackend();
    await _pump(tester, backend);
    await tester.tap(find.text('未命名會議'));
    await _settle(tester);

    await tester.tap(_saveButton);
    await _settle(tester);
    expect(backend.patched, isEmpty);
    expect(find.text('未命名會議'), findsOneWidget);
  });

  testWidgets('存檔失敗:說明原因,標題維持原本的', (tester) async {
    final backend = _TitleBackend(fail: true);
    await _pump(tester, backend);
    await tester.tap(find.text('未命名會議'));
    await _settle(tester);

    await tester.enterText(find.byType(TextField), 'Q4 產品規劃會議');
    await tester.tap(_saveButton);
    await _settle(tester);

    expect(find.text('網路連線失敗'), findsOneWidget);
    expect(find.text('未命名會議'), findsOneWidget);
    expect(find.text('Q4 產品規劃會議'), findsNothing);
  });
}
