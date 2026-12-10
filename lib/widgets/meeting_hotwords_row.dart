import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../models/meeting.dart';
import '../providers/hotwords_controller.dart';
import '../providers/meetings_controller.dart';
import '../providers/service_providers.dart';
import '../services/retranscribe.dart';
import 'hotword_picker.dart';
import 'tag_editor_row.dart';
import 'upload_progress_dialog.dart';

/// 會議詳情頁的本場熱詞(標籤列底下),旁邊是「重新轉錄」。
///
/// 熱詞只影響之後的轉錄 —— 錄完才發現名詞聽錯、補上的熱詞,要重新轉錄這場才會
/// 套用。重新轉錄會把逐字稿整份換掉,所以按下前先講清楚會失去什麼。
class MeetingHotwordsRow extends ConsumerStatefulWidget {
  const MeetingHotwordsRow({super.key, required this.meeting, this.audioPath});

  final Meeting meeting;

  /// 手機上的錄音檔;沒有就不能重新轉錄。
  final String? audioPath;

  @override
  ConsumerState<MeetingHotwordsRow> createState() => _MeetingHotwordsRowState();
}

class _MeetingHotwordsRowState extends ConsumerState<MeetingHotwordsRow> {
  bool _busy = false;

  /// 在這裡改過熱詞:提醒要重新轉錄才會套用到這場。
  bool _edited = false;

  Future<void> _save(List<String> words) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(backendProvider)
          .updateMeeting(widget.meeting.id, hotwords: words);
      // 以 server 回來的為準(它會去重、限長);清單也要更新,別場的建議才看得到
      ref.invalidate(meetingProvider(widget.meeting.id));
      ref.invalidate(meetingsListProvider);
      if (mounted) setState(() => _edited = true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is ApiException ? e.message : '熱詞儲存失敗:$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retranscribe(List<String> general) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('用熱詞重新轉錄?'),
        content: Text(
            '會用手機上的錄音檔,套用目前的熱詞(本場 ${widget.meeting.hotwords.length} 個、'
            '通用 ${general.length} 個)把整場重新轉成逐字稿,需要幾分鐘。\n\n'
            '完成後逐字稿會整份換新:你手動改過的錯字、說話者名字都會不見。'
            '摘要不會跟著更新,需要的話請到「摘要」頁按「重新產生摘要」。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('重新轉錄')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    // 先取好收尾要用的東西:上傳要好幾分鐘,期間這個畫面可能已經不在了
    final container = ProviderScope.containerOf(context, listen: false);
    final navigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const UploadProgressDialog(title: '正在送出重新轉錄…'),
    );
    try {
      await retranscribe(container, widget.meeting.id, widget.audioPath!);
      if (navigator.mounted) navigator.pop();
      messenger.showSnackBar(
          const SnackBar(content: Text('已送出重新轉錄,完成後逐字稿會自動更新')));
      if (mounted) setState(() => _edited = false);
    } catch (e) {
      if (navigator.mounted) navigator.pop();
      messenger.showSnackBar(SnackBar(
          content: Text(e is ApiException ? e.message : '重新轉錄失敗:$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final m = widget.meeting;
    final general =
        ref.watch(userHotwordsProvider).valueOrNull ?? const <String>[];
    final canRetranscribe = widget.audioPath != null &&
        m.status == MeetingStatus.ready &&
        (m.hotwords.isNotEmpty || general.isNotEmpty);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TagEditorRow(
                  tags: m.hotwords,
                  onChanged: _save,
                  busy: _busy,
                  emptyLabel: '加本場熱詞',
                  addLabel: '熱詞',
                  icon: Icons.spellcheck_rounded,
                  pick: (ctx, existing) => showHotwordPicker(ctx,
                      existing: existing, alsoApplied: general),
                ),
              ),
              if (canRetranscribe)
                TextButton.icon(
                  onPressed: _busy ? null : () => _retranscribe(general),
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 15),
                  label: const Text('重新轉錄'),
                ),
            ],
          ),
          if (_edited && canRetranscribe)
            Padding(
              padding: const EdgeInsets.only(left: 20, top: 2),
              child: Text('熱詞只會用在之後的轉錄;要套用到這場,請按「重新轉錄」。',
                  style: TextStyle(fontSize: 11.5, color: scheme.outline)),
            ),
        ],
      ),
    );
  }
}
