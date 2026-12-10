/// 熱詞(ASR context biasing):先把專有名詞告訴辨識模型,會聽得更準。
///
/// 分兩層,server 合併後送模型(同一個詞以本場的寫法為準):
/// - 通用熱詞:跟著帳號,每場會議都會用(部門簡稱、常出現的人名)
/// - 本場熱詞:只用在這場(專案代號、這次的與會者)
///
/// 只影響之後才轉成文字的音訊:開始錄音時讀一次,錄音中途改了對這場無效;
/// 上傳音檔(含重新轉錄)時也會套用。
library;

/// 單一個詞的上限,與 server 一致(超過會被截斷)。
const kHotwordMaxLength = 40;

/// 一份熱詞表最多幾個,與 server 一致(超過的會被丟掉)。
const kHotwordMaxCount = 200;

/// 一次貼上多個詞時的分隔:頓號、逗號、分號、換行。
final _separators = RegExp(r'[、,，;；\n\r]+');

/// 把使用者輸入或貼上的文字拆成一個個熱詞(整理規則同 [normalizeHotwords])。
List<String> splitHotwords(String text, {int max = kHotwordMaxCount}) =>
    normalizeHotwords(text.split(_separators), max: max);

/// 去空白、去空字串、去重(不分大小寫,保留第一次出現的寫法與順序)、限長、
/// 最多 [max] 個。
///
/// 規則與 server 的 `norm_hotwords` 相同 —— App 先整理好,顯示的就是實際生效的。
List<String> normalizeHotwords(Iterable<String> words,
    {int max = kHotwordMaxCount}) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in words) {
    var w = raw.trim();
    if (w.length > kHotwordMaxLength) w = w.substring(0, kHotwordMaxLength);
    if (w.isEmpty || !seen.add(w.toLowerCase())) continue;
    out.add(w);
    if (out.length == max) break;
  }
  return out;
}
