import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/glass.dart';
import '../../routing/app_router.dart';
import '../../services/audio_import.dart';
import '../../services/incoming_file.dart';
import '../../widgets/upload_progress_dialog.dart';
import '../assistant/assistant_screen.dart';
import '../meetings/meetings_list_screen.dart';
import '../settings/settings_screen.dart';

/// 底部三分頁:會議記錄 / AI 助理(跨全部會議)/ 設定。
/// 用 IndexedStack 保留各分頁狀態。
class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  int _index = 0;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 原生端收到分享時會主動通知(App 已開著的情況即時反應)。
    IncomingFile.onIncoming(_checkIncomingFile);
    // 由分享動作冷啟動 App 時,檔案已在原生端等著。
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkIncomingFile());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App 已在執行時被分享喚起:回到前景才拿得到。
    if (state == AppLifecycleState.resumed) _checkIncomingFile();
  }

  /// 取走並匯入從其他 App 分享進來的音檔(例如 iPhone 語音備忘錄)。
  Future<void> _checkIncomingFile() async {
    if (_importing) return;
    final path = await IncomingFile.take();
    if (path == null || !mounted) return;

    _importing = true;
    // 先取好 container / navigator / router / messenger,結束時不依賴本 widget 還在:
    // 上傳要好幾分鐘,期間首頁若被換掉(曾因 deep link 變成 Page Not Found),
    // 用 `mounted` 判斷就永遠不會關掉進度視窗 —— server 早已完成,畫面卻一直卡著。
    // 匯入本身也不能用本 widget 的 ref(卸載後一用就丟例外),見 importAudioFile。
    final container = ProviderScope.containerOf(context, listen: false);
    final navigator = Navigator.of(context, rootNavigator: true);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const UploadProgressDialog(title: '正在匯入分享的音檔…'),
    );
    try {
      final meetingId = await importAudioFile(container, path);
      if (navigator.mounted) navigator.pop(); // 關閉「處理中」
      router.push(Routes.meeting(meetingId));
    } catch (e) {
      if (navigator.mounted) navigator.pop();
      messenger.showSnackBar(SnackBar(
        content: Text(e is ApiException ? e.message : '匯入分享的音檔失敗:$e'),
      ));
    } finally {
      _importing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // 內容延伸到浮動分頁列底下;各頁的 MediaQuery 底部 padding 會含分頁列高度
      extendBody: true,
      body: IndexedStack(
        index: _index,
        children: const [
          MeetingsListScreen(),
          // 跨全部會議的助理(scope 空);與個別會議詳情內的助理分頁區分。
          AssistantScreen(scope: '', title: 'AI 助理'),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: GlassTabBar(
                  selectedIndex: _index,
                  onSelected: (i) => setState(() => _index = i),
                  items: const [
                    GlassTabItem(
                      icon: Icons.description_outlined,
                      selectedIcon: Icons.description,
                      label: '會議記錄',
                    ),
                    GlassTabItem(
                      icon: Icons.auto_awesome_outlined,
                      selectedIcon: Icons.auto_awesome,
                      label: 'AI 助理',
                    ),
                    GlassTabItem(
                      icon: Icons.settings_outlined,
                      selectedIcon: Icons.settings,
                      label: '設定',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // 錄音鈕獨立在分頁列旁,哪個分頁都能一按就錄
              _RecordButton(onTap: () => context.push(Routes.record)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 分頁列的一個項目。
class GlassTabItem {
  const GlassTabItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

/// 浮動的玻璃分頁列(iOS 26 風格):整條是模糊玻璃,選中的項目墊一層主色淡底。
class GlassTabBar extends StatelessWidget {
  const GlassTabBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<GlassTabItem> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final glass = Glass.of(context);
    return GlassChrome(
      padding: const EdgeInsets.all(4),
      child: SizedBox(
        height: 54,
        child: Row(
          children: [
            for (var i = 0; i < items.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == selectedIndex,
                  child: Material(
                    color: i == selectedIndex
                        ? glass.accentTint
                        : Colors.transparent,
                    shape: const StadiumBorder(),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () => onSelected(i),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            i == selectedIndex
                                ? items[i].selectedIcon
                                : items[i].icon,
                            size: 23,
                            color: i == selectedIndex
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            items[i].label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: i == selectedIndex
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: i == selectedIndex
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final red = Glass.of(context).record;
    return Tooltip(
      message: '開始錄音',
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: red.withValues(alpha: 0.32),
                blurRadius: 20,
                offset: const Offset(0, 6)),
          ],
        ),
        child: Material(
          color: red,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const SizedBox(
              width: 62,
              height: 62,
              child: Icon(Icons.mic_rounded, color: Colors.white, size: 28),
            ),
          ),
        ),
      ),
    );
  }
}
