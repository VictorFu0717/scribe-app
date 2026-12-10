import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/hotwords_controller.dart';
import '../services/hotwords.dart';

/// 開啟「加熱詞」面板。回傳要加上的熱詞(可一次多個);取消回 null。
///
/// [existing] 是這份熱詞表已有的,[alsoApplied] 是另一層已經會套用的(在本場熱詞
/// 裡就是通用熱詞)—— 兩者都不再出現在建議裡,免得重複加。
Future<List<String>?> showHotwordPicker(
  BuildContext context, {
  required List<String> existing,
  List<String> alsoApplied = const [],
}) =>
    showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      builder: (_) =>
          _HotwordPickerSheet(existing: existing, alsoApplied: alsoApplied),
    );

class _HotwordPickerSheet extends ConsumerStatefulWidget {
  const _HotwordPickerSheet({required this.existing, required this.alsoApplied});
  final List<String> existing;
  final List<String> alsoApplied;

  @override
  ConsumerState<_HotwordPickerSheet> createState() =>
      _HotwordPickerSheetState();
}

class _HotwordPickerSheetState extends ConsumerState<_HotwordPickerSheet> {
  final _ctrl = TextEditingController();

  /// 建議最多列幾個 —— 打字會再篩,不必一次全列。
  static const _maxSuggestions = 30;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final words = splitHotwords(_ctrl.text);
    if (words.isNotEmpty) Navigator.pop(context, words);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final typed = splitHotwords(_ctrl.text);
    final query = _ctrl.text.trim().toLowerCase();
    final taken = {
      for (final w in [...widget.existing, ...widget.alsoApplied]) w.toLowerCase()
    };
    final suggestions = ref
        .watch(hotwordSuggestionsProvider)
        .where((s) =>
            !taken.contains(s.word.toLowerCase()) &&
            s.word.toLowerCase().contains(query))
        .take(_maxSuggestions)
        .toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 0),
              child: Row(
                children: [
                  const Text('加熱詞',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                  '先把專有名詞告訴辨識模型,會聽得更準。可以一次貼上多個,用頓號、逗號或換行分隔。',
                  style: TextStyle(fontSize: 12.5, color: scheme.outline)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _ctrl,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  hintText: '例如:鵬程專案、林昱廷',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (suggestions.isNotEmpty)
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Text('建議',
                          style: TextStyle(fontSize: 12, color: scheme.outline)),
                    ),
                    for (final s in suggestions)
                      ListTile(
                        dense: true,
                        leading: Icon(
                            s.isSpeaker
                                ? Icons.person_outline_rounded
                                : Icons.history_rounded,
                            size: 18,
                            color: scheme.outline),
                        title: Text(s.word),
                        trailing: Text(
                            s.isSpeaker ? '說話者' : '${s.meetings} 場用過',
                            style: TextStyle(fontSize: 12, color: scheme.outline)),
                        onTap: () => Navigator.pop(context, [s.word]),
                      ),
                  ],
                ),
              ),
            if (typed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _submit,
                    child: Text(typed.length == 1
                        ? '加上「${typed.single}」'
                        : '加上 ${typed.length} 個'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
