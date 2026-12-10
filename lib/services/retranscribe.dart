import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/meetings_controller.dart';
import '../providers/service_providers.dart';
import '../providers/speaker_names_controller.dart';
import '../providers/transcript_edits_controller.dart';
import '../providers/upload_progress_controller.dart';
import 'background_task.dart';

/// 用手機上的錄音檔整場重新轉錄。失敗時丟出例外,由呼叫端顯示訊息。
///
/// 由兩處共用:沒有逐字稿時的補救畫面,以及「用熱詞重新轉錄」。server 收到後會
/// 套用目前的熱詞(本場 + 通用),轉完把逐字稿**整份換掉**。所以上傳成功後,疊在
/// 舊逐字稿上的本機修訂(錯字、說話者名字)一併清掉 —— 段落都換了,留著只會對到
/// 錯的地方。上傳進度寫進 [uploadProgressProvider],畫面自己顯示對話框。
///
/// 取 [ProviderContainer] 而非 WidgetRef:上傳可能好幾分鐘,期間畫面可能被換掉。
Future<void> retranscribe(
    ProviderContainer container, String meetingId, String audioPath) async {
  final progress = container.read(uploadProgressProvider.notifier);
  progress.begin(UploadPhase.uploading);
  try {
    await BackgroundTask.run(() => container.read(backendProvider).uploadAudio(
          meetingId,
          audioPath,
          config: container.read(transcriptionConfigProvider),
          onProgress: progress.onBytes,
        ));
  } finally {
    progress.reset();
  }
  await container.read(transcriptEditStoreProvider).clearAll(meetingId);
  await container.read(speakerNameStoreProvider).clear(meetingId);
  container.invalidate(transcriptEditsProvider(meetingId));
  container.invalidate(speakerPrefsProvider(meetingId));
  // 重新拉狀態與逐字稿(server 會轉為處理中,詳情頁本身會輪詢)。
  container.invalidate(meetingProvider(meetingId));
  container.invalidate(rawTranscriptProvider(meetingId));
}
