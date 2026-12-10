import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../providers/hotwords_controller.dart';
import '../../services/hotwords.dart';
import '../../widgets/hotword_picker.dart';
import '../../widgets/tag_editor_row.dart';

/// 設定 → 熱詞:管理通用熱詞(跟著帳號,每場會議都會套用)。
///
/// 平常用標籤樣式一個一個加刪;要一次貼上整份名單時切到「批次編輯」,一行一個。
class HotwordsScreen extends ConsumerStatefulWidget {
  const HotwordsScreen({super.key});

  @override
  ConsumerState<HotwordsScreen> createState() => _HotwordsScreenState();
}

class _HotwordsScreenState extends ConsumerState<HotwordsScreen> {
  bool _busy = false;

  /// 批次編輯中的文字;null = 不在批次編輯。
  TextEditingController? _batch;

  @override
  void dispose() {
    _batch?.dispose();
    super.dispose();
  }

  Future<bool> _save(List<String> words) async {
    setState(() => _busy = true);
    try {
      await ref.read(userHotwordsProvider.notifier).save(words);
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is ApiException ? e.message : '熱詞儲存失敗:$e')));
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startBatch(List<String> words) =>
      setState(() => _batch = TextEditingController(text: words.join('\n')));

  void _endBatch() {
    _batch?.dispose();
    setState(() => _batch = null);
  }

  Future<void> _saveBatch() async {
    if (await _save(splitHotwords(_batch!.text)) && mounted) _endBatch();
  }

  @override
  Widget build(BuildContext context) {
    final words = ref.watch(userHotwordsProvider);
    final batch = _batch;
    return Scaffold(
      appBar: AppBar(
        title: const Text('熱詞'),
        actions: [
          if (batch == null && words.hasValue)
            TextButton(
              onPressed: _busy ? null : () => _startBatch(words.value!),
              child: const Text('批次編輯'),
            ),
        ],
      ),
      body: words.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _LoadError(
          message: e is ApiException ? e.message : '$e',
          onRetry: () => ref.invalidate(userHotwordsProvider),
        ),
        data: (list) =>
            batch == null ? _buildChips(list) : _buildBatch(batch),
      ),
    );
  }

  Widget _buildChips(List<String> list) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Text('先把專有名詞告訴辨識模型,逐字稿會準很多。',
            style: TextStyle(fontSize: 14, color: scheme.onSurface)),
        const SizedBox(height: 4),
        Text('適合放部門簡稱、常出現的人名、產品名稱;一般詞彙不用放。放多一點沒關係。',
            style: TextStyle(fontSize: 12.5, color: scheme.outline)),
        const SizedBox(height: 16),
        Row(
          children: [
            const Text('通用熱詞',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${list.length}/$kHotwordMaxCount',
                style: TextStyle(fontSize: 12, color: scheme.outline)),
          ],
        ),
        const SizedBox(height: 8),
        TagEditorRow(
          tags: list,
          onChanged: _save,
          busy: _busy,
          emptyLabel: '加熱詞',
          addLabel: '熱詞',
          icon: Icons.spellcheck_rounded,
          pick: (ctx, existing) => showHotwordPicker(ctx, existing: existing),
        ),
        const SizedBox(height: 20),
        Text(
            '每場會議都會套用。只影響之後的錄音與上傳;已經轉好的逐字稿,'
            '可以到該場會議按「用熱詞重新轉錄」。\n'
            '某場會議專屬的詞(專案代號、這次的與會者),在開始錄音前加成「本場熱詞」就好。',
            style: TextStyle(fontSize: 12.5, color: scheme.outline, height: 1.5)),
      ],
    );
  }

  Widget _buildBatch(TextEditingController ctrl) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: ctrl,
      builder: (context, value, _) {
        // 不設上限地數一次,才知道有沒有超過(超過的存檔時會被丟掉)
        final all = splitHotwords(value.text, max: 1 << 30).length;
        final over = all > kHotwordMaxCount;
        final n = over ? kHotwordMaxCount : all;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            Text('一行一個(也可以用頓號、逗號分隔),重複的會自動去掉。',
                style: TextStyle(fontSize: 12.5, color: scheme.outline)),
            const SizedBox(height: 10),
            TextField(
              controller: ctrl,
              autofocus: true,
              minLines: 8,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                hintText: '衛福部\n社家署\n鵬程專案',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            Text(
                over
                    ? '$n/$kHotwordMaxCount(超過 $kHotwordMaxCount 個,多的會被丟掉)'
                    : '$n/$kHotwordMaxCount',
                style: TextStyle(
                    fontSize: 12, color: over ? scheme.error : scheme.outline)),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                    onPressed: _busy ? null : _endBatch,
                    child: const Text('取消')),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy ? null : _saveBatch,
                  child: _busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('儲存'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('讀不到熱詞:$message', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('重試')),
          ],
        ),
      ),
    );
  }
}
