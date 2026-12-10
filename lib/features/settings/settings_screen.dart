import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/glass.dart';
import '../../providers/auth_controller.dart';
import '../../providers/hotwords_controller.dart';
import '../../providers/settings_controller.dart';
import '../../providers/translation_models_controller.dart';
import '../../services/on_device_translator.dart';
import '../../widgets/language_picker.dart';
import '../../widgets/speaker_count_picker.dart';
import 'hotwords_screen.dart';
import 'server_address_field.dart';
import 'storage_cleanup_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final auth = ref.watch(authControllerProvider);
    // 分頁裡用大標題;從登入頁推進來時要有返回鍵
    final pushed = ModalRoute.of(context)?.canPop ?? false;

    return Scaffold(
      appBar: pushed ? AppBar(title: const Text('設定')) : null,
      body: ListView(
        padding: EdgeInsets.only(
            bottom: 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          if (!pushed)
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text('設定',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontSize: 34, letterSpacing: -0.6, height: 1.3)),
              ),
            ),
          _Group(title: '連線', children: [
            SwitchListTile(
              title: const Text('使用 Mock 模式'),
              subtitle: const Text('無需 server 即可示範完整流程'),
              value: settings.useMock,
              onChanged: notifier.setUseMock,
            ),
            if (!settings.useMock) ...[
              SwitchListTile(
                title: const Text('略過登入(開發用)'),
                subtitle: const Text('後端尚未做帳號驗證時,直接進入 App'),
                value: !settings.requireLogin,
                onChanged: (v) => notifier.setRequireLogin(!v),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: ServerAddressField(),
              ),
            ],
          ]),
          if (!settings.useMock)
            _note('App 只連這一個位址;逐字稿、摘要、AI 助理都由 server 內部處理'
                '(不直連任何模型服務)。'),

          _Group(title: '轉錄', children: [
            SwitchListTile(
              title: const Text('錄音時螢幕常亮'),
              subtitle: const Text('避免自動鎖屏中斷長時間背景錄音'),
              value: settings.keepScreenOn,
              onChanged: notifier.setKeepScreenOn,
            ),
            SwitchListTile(
              title: const Text('說話者辨識(diarization)'),
              subtitle: const Text('逐字稿標示不同說話者'),
              value: settings.diarization,
              onChanged: notifier.setDiarization,
            ),
            if (settings.diarization)
              ListTile(
                title: const Text('指定說話者人數'),
                subtitle: Text(settings.speakerCount == null
                    ? '自動偵測'
                    : '${settings.speakerCount} 人'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _pickSpeakerCount(notifier, settings),
              ),
            // 熱詞跟著帳號存在 server;登入前(從登入頁進設定)讀不到,不顯示
            if (auth.status == AuthStatus.authenticated)
              ListTile(
                leading: const Icon(Icons.spellcheck_rounded),
                title: const Text('熱詞(專有名詞)'),
                subtitle: Text(ref.watch(userHotwordsProvider).maybeWhen(
                    data: (w) => w.isEmpty
                        ? '讓辨識認得部門簡稱、人名、產品名稱'
                        : '已設定 ${w.length} 個,每場會議都會套用',
                    orElse: () => '讓辨識認得部門簡稱、人名、產品名稱')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                    glassPageRoute((_) => const HotwordsScreen())),
              ),
          ]),

          _Group(title: '翻譯(新錄音的預設)', children: [
            SwitchListTile(
              title: const Text('錄音時開啟翻譯'),
              subtitle: const Text('錄音中顯示雙語字幕。每場會議可在該會議的逐字稿頁個別開關'),
              value: settings.translationEnabled,
              onChanged: (v) async {
                await notifier.setTranslationEnabled(v);
                // 一開啟就先把目前方向的模型備妥,不要等到開會才下載。
                if (v) {
                  final s = ref.read(settingsProvider);
                  ref.read(translationModelsProvider.notifier).ensureDownloaded(
                      [s.translationSource, s.translationTarget]);
                }
              },
            ),
            if (settings.translationEnabled) ...[
              // 來源/目標各自一列(直觀),下方「交換方向」一鍵反轉。
              ListTile(
                leading: const Icon(Icons.record_voice_over_outlined),
                title: const Text('預設:說話的語言'),
                subtitle:
                    Text(translationLanguageLabel(settings.translationSource)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final code = await showLanguagePicker(context,
                      title: '說話的語言', current: settings.translationSource);
                  if (code != null) {
                    await notifier.setTranslationLanguages(source: code);
                    await ref
                        .read(translationModelsProvider.notifier)
                        .ensureDownloaded([code]);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.translate_rounded),
                title: const Text('預設:翻譯成'),
                subtitle:
                    Text(translationLanguageLabel(settings.translationTarget)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () async {
                  final code = await showLanguagePicker(context,
                      title: '翻譯成', current: settings.translationTarget);
                  if (code != null) {
                    await notifier.setTranslationLanguages(target: code);
                    await ref
                        .read(translationModelsProvider.notifier)
                        .ensureDownloaded([code]);
                  }
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await notifier.swapTranslationLanguages();
                        final s = ref.read(settingsProvider);
                        await ref
                            .read(translationModelsProvider.notifier)
                            .ensureDownloaded(
                                [s.translationSource, s.translationTarget]);
                      },
                      icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: Text(
                          '交換方向(改成 '
                          '${translationLanguageLabel(settings.translationTarget)}'
                          ' → '
                          '${translationLanguageLabel(settings.translationSource)})'),
                      style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact),
                    ),
                    const SizedBox(height: 8),
                    _ModelStatusTile(codes: [
                      settings.translationSource,
                      settings.translationTarget
                    ]),
                  ],
                ),
              ),
            ],
          ]),
          if (settings.translationEnabled)
            _note('這裡設定的是**新錄音**的預設值;既有會議請到該會議的逐字稿頁開啟翻譯,'
                '各場會議互不影響。翻譯在手機上離線進行,每個語言模型約 30MB,'
                'App 啟動時會自動先備妥中文與英文。'),

          _Group(title: '儲存空間', children: [
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('清理錄音檔'),
              subtitle: const Text('找出已刪除會議留下的錄音,釋放手機空間'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                  glassPageRoute((_) => const StorageCleanupScreen())),
            ),
          ]),

          const _Group(title: '關於', children: [
            ListTile(
              title: Text('版本'),
              subtitle: Text('${AppConfig.appName} · MVP (Flutter)'),
            ),
          ]),

          // 帳號:登出(僅已登入時顯示)。
          if (auth.isAuthenticated)
            _Group(title: '帳號', children: [
              ListTile(
                leading: Icon(Icons.logout_rounded,
                    color: Theme.of(context).colorScheme.error),
                title: Text('登出',
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
                onTap: () => ref.read(authControllerProvider.notifier).logout(),
              ),
            ]),
        ],
      ),
    );
  }

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Text(text,
            style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: Theme.of(context).colorScheme.outline)),
      );

  Future<void> _pickSpeakerCount(
      SettingsController notifier, Settings settings) async {
    final result = await showSpeakerCountPicker(context);
    if (result == null) return;
    notifier.setSpeakerCount(result == -1 ? null : result);
  }

}

/// 設定的一組:標題 + 一張玻璃卡片,卡片內各列之間有細分隔線(iOS 設定的樣式)。
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(32, 22, 20, 8),
          child: Text(title,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GlassCard(
            padding: EdgeInsets.zero,
            radius: 18,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16),
                  children[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 顯示目前翻譯方向所需語言模型的狀態,並可手動下載/重試。
///
/// ML Kit 的下載 API 不回報進度,所以「下載中」只能顯示為進行中而非百分比。
class _ModelStatusTile extends ConsumerStatefulWidget {
  const _ModelStatusTile({required this.codes});
  final List<String> codes;

  @override
  ConsumerState<_ModelStatusTile> createState() => _ModelStatusTileState();
}

class _ModelStatusTileState extends ConsumerState<_ModelStatusTile> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(_ModelStatusTile old) {
    super.didUpdateWidget(old);
    if (old.codes.join() != widget.codes.join()) _refresh();
  }

  void _refresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(translationModelsProvider.notifier).refresh(widget.codes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final models = ref.watch(translationModelsProvider);
    final scheme = Theme.of(context).colorScheme;
    final notifier = ref.read(translationModelsProvider.notifier);
    LanguageModelState st(String c) =>
        models[c]?.state ?? LanguageModelState.unknown;
    final needsAction = widget.codes.any((c) =>
        st(c) == LanguageModelState.absent ||
        st(c) == LanguageModelState.failed);

    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('語言模型',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.outline)),
          const SizedBox(height: 4),
          for (final code in widget.codes)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _icon(st(code), scheme),
                      const SizedBox(width: 6),
                      Text(
                        '${translationLanguageLabel(code)} · ${_label(st(code))}',
                        style: TextStyle(fontSize: 12.5, color: scheme.outline),
                      ),
                    ],
                  ),
                  // 失敗原因直接顯示,才能判斷是網路、權限還是 ML Kit 本身的問題。
                  if (models[code]?.error != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 20, top: 2),
                      child: Text(models[code]!.error!,
                          style:
                              TextStyle(fontSize: 11.5, color: scheme.error)),
                    ),
                ],
              ),
            ),
          if (needsAction)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton.icon(
                onPressed: () => notifier.ensureDownloaded(widget.codes),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('下載缺少的語言模型'),
                style:
                    OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
            ),
        ],
      ),
    );
  }

  Widget _icon(LanguageModelState s, ColorScheme scheme) {
    switch (s) {
      case LanguageModelState.ready:
        return Icon(Icons.check_circle_rounded, size: 14, color: scheme.primary);
      case LanguageModelState.downloading:
        return SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(strokeWidth: 2, color: scheme.primary),
        );
      case LanguageModelState.failed:
        return Icon(Icons.error_outline_rounded, size: 14, color: scheme.error);
      case LanguageModelState.absent:
        return Icon(Icons.cloud_download_outlined,
            size: 14, color: scheme.outline);
      case LanguageModelState.unknown:
        return Icon(Icons.help_outline_rounded, size: 14, color: scheme.outline);
    }
  }

  String _label(LanguageModelState s) => switch (s) {
        LanguageModelState.ready => '已就緒(可離線)',
        LanguageModelState.downloading => '下載中…',
        LanguageModelState.failed => '下載失敗,可重試',
        LanguageModelState.absent => '尚未下載(約 30MB)',
        LanguageModelState.unknown => '檢查中…',
      };
}
