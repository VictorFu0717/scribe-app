import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../models/meeting.dart';
import '../providers/meetings_controller.dart';
import '../providers/service_providers.dart';

/// 會議詳情頁上方的標題,點一下可以改名。
///
/// 標題原本只能在開始錄音前填,錄完、轉成逐字稿後就改不了 —— 但會議該叫什麼,
/// 常常要開完才知道。改名存回 server(`PATCH /meetings/{id}`):助理檢索時是即時
/// 讀 server 上的標題,改完問「XX 會議談了什麼」就認得新名字。
class MeetingTitleButton extends ConsumerStatefulWidget {
  const MeetingTitleButton({super.key, required this.meeting});

  final Meeting meeting;

  @override
  ConsumerState<MeetingTitleButton> createState() => _MeetingTitleButtonState();
}

class _MeetingTitleButtonState extends ConsumerState<MeetingTitleButton> {
  bool _saving = false;

  /// 剛改的新名稱:server 回來的會議資料換成新名字之前先顯示它,
  /// 免得關掉對話框後標題又閃回舊名字。
  String? _pending;

  @override
  void didUpdateWidget(MeetingTitleButton old) {
    super.didUpdateWidget(old);
    // 只在標題真的變了才放掉:改名前就發出的輪詢可能晚到,帶回來的還是舊名字。
    if (widget.meeting.title != old.meeting.title) _pending = null;
  }

  Future<void> _rename() async {
    final current = _pending ?? widget.meeting.title;
    final title = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(initial: current),
    );
    if (title == null || title == current || !mounted) return;

    setState(() {
      _saving = true;
      _pending = title;
    });
    try {
      final saved = await ref
          .read(backendProvider)
          .updateMeeting(widget.meeting.id, title: title);
      if (mounted) setState(() => _pending = saved.title); // 以 server 的為準(它會限長)
      ref.invalidate(meetingProvider(widget.meeting.id));
      ref.invalidate(meetingsListProvider); // 清單上的名字也要換
    } catch (e) {
      if (!mounted) return;
      setState(() => _pending = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e is ApiException ? e.message : '改名失敗:$e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: '重新命名',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: _saving ? null : _rename,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  _pending ?? widget.meeting.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              // 鉛筆讓人看得出標題可以點;存檔中換成轉圈
              _saving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(Icons.edit_outlined, size: 18, color: scheme.outline),
            ],
          ),
        ),
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});
  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  // 預設全選:最常見的是把「未命名會議」整個換掉,直接打字就好
  late final TextEditingController _ctrl = TextEditingController(
      text: widget.initial)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  String get _value => _ctrl.text.trim();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (_value.isEmpty) return;
    Navigator.pop(context, _value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('重新命名'),
      content: TextField(
        controller: _ctrl,
        autofocus: true,
        textInputAction: TextInputAction.done,
        // 與 server 的上限一致(超過會被截斷)
        inputFormatters: [LengthLimitingTextInputFormatter(200)],
        decoration: const InputDecoration(hintText: '會議名稱'),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消')),
        FilledButton(
            onPressed: _value.isEmpty ? null : _submit,
            child: const Text('儲存')),
      ],
    );
  }
}
