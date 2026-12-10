import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_assistant/models/meeting.dart';
import 'package:meeting_assistant/models/transcription_config.dart';
import 'package:meeting_assistant/providers/meetings_controller.dart';
import 'package:meeting_assistant/providers/service_providers.dart';
import 'package:meeting_assistant/providers/settings_controller.dart';
import 'package:meeting_assistant/services/audio_import.dart';
import 'package:meeting_assistant/services/backend.dart';
import 'package:meeting_assistant/services/mock_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 建會議立即完成;上傳卡在 [gate],模擬大檔要傳好幾分鐘。
class _SlowUploadBackend extends MockBackend {
  final gate = Completer<void>();
  final uploaded = <String>[];
  int listCalls = 0;

  @override
  Future<Meeting> createMeeting({
    required String title,
    List<String>? tags,
    List<String>? hotwords,
  }) async =>
      Meeting(id: 'm_imp', title: title, createdAt: DateTime(2026, 12, 2));

  @override
  Future<Meeting> uploadAudio(
    String meetingId,
    String filePath, {
    required TranscriptionConfig config,
    UploadProgressCallback? onProgress,
  }) async {
    await gate.future;
    uploaded.add(meetingId);
    return Meeting(id: meetingId, title: '', createdAt: DateTime(2026, 12, 2));
  }

  @override
  Future<List<Meeting>> listMeetings({List<String>? tags}) async {
    listCalls++;
    return const [];
  }
}

/// 一出現就開始匯入的畫面(相當於 HomeShell 收到分享的音檔)。
class _StartsImport extends ConsumerStatefulWidget {
  const _StartsImport({required this.onStart});
  final void Function(Future<String>) onStart;

  @override
  ConsumerState<_StartsImport> createState() => _StartsImportState();
}

class _StartsImportState extends ConsumerState<_StartsImport> {
  @override
  void initState() {
    super.initState();
    // 與 HomeShell 相同:畫面出來後才開始(build 期間不能改 provider)
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.onStart(
        importAudioFile(
          ProviderScope.containerOf(context, listen: false),
          '/不存在/客戶訪談.m4a',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('匯入途中畫面被換掉,上傳照樣完成、會議清單照樣更新', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final backend = _SlowUploadBackend();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        backendProvider.overrideWithValue(backend),
      ],
    );
    addTearDown(container.dispose);
    // 有人在看會議清單,才看得出匯入完有沒有叫它重新整理
    final sub = container.listen(meetingsListProvider, (_, _) {});
    addTearDown(sub.close);
    await tester.pump();
    final listCallsBefore = backend.listCalls;

    Future<String>? running;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: _StartsImport(onStart: (f) => running = f)),
      ),
    );

    // 上傳進行中,首頁整個被換掉(先前 deep link 把首頁換成 Page Not Found 就是這樣)
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Text('Page Not Found')),
      ),
    );
    backend.gate.complete();

    // 舊版這裡會丟 StateError:Cannot use "ref" after the widget was disposed.
    // 檔案明明傳完、server 也轉好了,使用者卻看到「匯入分享的音檔失敗」。
    expect(await running!, 'm_imp');
    expect(backend.uploaded, ['m_imp']);
    await tester.pump();
    expect(backend.listCalls, greaterThan(listCallsBefore));
  });
}
