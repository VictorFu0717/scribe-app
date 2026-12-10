import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/hotwords.dart';
import 'auth_controller.dart';
import 'meetings_controller.dart';
import 'service_providers.dart';

/// 使用者的通用熱詞(存在 server、跟著帳號,每場會議都會套用)。
final userHotwordsProvider =
    AsyncNotifierProvider<UserHotwordsController, List<String>>(
        UserHotwordsController.new);

class UserHotwordsController extends AsyncNotifier<List<String>> {
  @override
  Future<List<String>> build() {
    // 換帳號(或換 server)要重抓,否則會顯示上一個人的熱詞
    ref.watch(authControllerProvider.select((s) => s.token?.accessToken));
    return ref.watch(backendProvider).getMyHotwords();
  }

  /// 整組覆寫,以 server 整理後的結果為準。失敗時丟出例外、維持原本的狀態。
  Future<void> save(List<String> words) async {
    final saved =
        await ref.read(backendProvider).setMyHotwords(normalizeHotwords(words));
    state = AsyncData(saved);
  }
}

/// 新增熱詞時的一個建議。
class HotwordSuggestion {
  const HotwordSuggestion(this.word, {this.meetings = 0, this.isSpeaker = false});

  final String word;

  /// 有幾場會議的本場熱詞用過它。
  final int meetings;

  /// 是以前在逐字稿裡改過的說話者名字。
  final bool isSpeaker;
}

/// 新增熱詞時的建議:其他會議用過的本場熱詞(用得多的排前面)+ 以前改過的說話者名字。
///
/// 同一個專案常連開好幾場,上一場的本場熱詞這場多半也用得到;人名則是辨識最容易
/// 聽錯的。autoDispose:說話者名字存在手機上、不會通知變更,每次打開面板重算一次。
final hotwordSuggestionsProvider =
    Provider.autoDispose<List<HotwordSuggestion>>((ref) {
  final meetings = ref.watch(meetingsListProvider).valueOrNull ?? const [];
  final counts = <String, int>{};
  final spelling = <String, String>{}; // 小寫 → 第一次看到的寫法(清單新的在前)
  for (final m in meetings) {
    for (final w in m.hotwords) {
      final k = w.toLowerCase();
      spelling.putIfAbsent(k, () => w);
      counts[k] = (counts[k] ?? 0) + 1;
    }
  }
  // 用得多的排前面;一樣多時新的會議在前(Dart 的 sort 不保證穩定,要明講)
  final keys = counts.keys.toList();
  final order = {for (var i = 0; i < keys.length; i++) keys[i]: i};
  keys.sort((a, b) {
    final byCount = counts[b]!.compareTo(counts[a]!);
    return byCount != 0 ? byCount : order[a]!.compareTo(order[b]!);
  });
  final out = [
    for (final k in keys) HotwordSuggestion(spelling[k]!, meetings: counts[k]!),
  ];
  for (final name in ref.read(speakerNameStoreProvider).allNames()) {
    if (!counts.containsKey(name.toLowerCase())) {
      out.add(HotwordSuggestion(name, isSpeaker: true));
    }
  }
  return out;
});
