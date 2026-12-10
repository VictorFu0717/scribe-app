import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_style.dart';
import '../../core/theme/glass.dart';
import '../../core/utils/formatters.dart';
import '../../models/meeting.dart';
import '../../providers/meetings_controller.dart';
import '../../providers/summary_controller.dart';
import '../../services/audio_file_picker.dart';
import '../../widgets/upload_progress_dialog.dart';
import '../../services/audio_import.dart';
import '../../routing/app_router.dart';
import '../../widgets/brand_wave.dart';
import '../meetings/meeting_detail_screen.dart';

class MeetingsListScreen extends ConsumerWidget {
  const MeetingsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meetings = ref.watch(meetingsListProvider);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => ref.read(meetingsListProvider.notifier).refresh(),
        child: CustomScrollView(
          slivers: [
            SliverSafeArea(
              bottom: false,
              sliver: SliverToBoxAdapter(
                child: _Header(onImport: () => _importAudio(context)),
              ),
            ),
            meetings.when(
              loading: () => const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator())),
              error: (e, _) => SliverFillRemaining(
                hasScrollBody: false,
                child: _ErrorView(
                  message: '$e',
                  onRetry: () =>
                      ref.read(meetingsListProvider.notifier).refresh(),
                ),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return const SliverFillRemaining(
                      hasScrollBody: false, child: _EmptyView());
                }
                // 「最近一場」:最新一場已轉好的會議,放大成卡片直接看重點;
                // 其餘(含還在轉錄的)列在下面。
                final latest = list
                    .where((m) => m.status == MeetingStatus.ready)
                    .firstOrNull;
                final others = [
                  for (final m in list)
                    if (m.id != latest?.id) m,
                ];
                return SliverPadding(
                  // 底部留出浮動分頁列的空間(HomeShell 的 extendBody 會算進 padding)
                  padding: EdgeInsets.fromLTRB(
                      16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
                  sliver: SliverList.list(
                    children: [
                      if (latest != null) _LatestMeetingCard(meeting: latest),
                      if (latest != null && others.isNotEmpty)
                        const _SectionHeader('其他會議'),
                      for (final m in others)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _MeetingCard(
                            meeting: m,
                            onTap: () => context.push(Routes.meeting(m.id)),
                            onDelete: () => ref
                                .read(meetingsListProvider.notifier)
                                .delete(m.id),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 匯入手機上現有的音檔 → 建會議 → 上傳給 server 背景轉錄 → 進詳情頁(會輪詢)。
  Future<void> _importAudio(BuildContext context) async {
    // 匯入不能用本畫面的 ref:上傳要好幾分鐘,期間畫面若被換掉,ref 一用就丟例外。
    // 趁現在畫面還在時取好 container(見 importAudioFile)。
    final container = ProviderScope.containerOf(context, listen: false);
    String? path;
    try {
      // Android 走自寫的 SAF 選檔(file_selector_android 會把整檔讀進記憶體,
      // 選大錄音檔會閃退);iOS 沿用 file_selector。見 AudioFilePicker。
      path = await AudioFilePicker.pick();
    } catch (e) {
      if (context.mounted) _toast(context, '選取檔案失敗:$e');
      return;
    }
    if (path == null) return; // 使用者取消

    if (context.mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const UploadProgressDialog(),
      );
    }
    try {
      // 與「從其他 App 分享進來的音檔」共用同一套匯入流程。
      final meetingId = await importAudioFile(container, path);
      if (context.mounted) {
        Navigator.of(context).pop(); // 關閉上傳中對話框
        context.push(Routes.meeting(meetingId));
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        _toast(context, e is ApiException ? e.message : '上傳失敗:$e');
      }
    }
  }

  void _toast(BuildContext context, String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

class _Header extends StatelessWidget {
  const _Header({required this.onImport});
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Text('會議記錄',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontSize: 34, letterSpacing: -0.6, height: 1.2)),
          ),
          GlassIconButton(
            icon: Icons.upload_file_rounded,
            tooltip: '上傳音檔',
            color: Theme.of(context).colorScheme.primary,
            onPressed: onImport,
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 10),
      child: Text(text,
          style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface)),
    );
  }
}

/// 首頁最上面的「最近一場」:不用點進去就看得到重點,一點就到逐字稿、摘要或助理。
class _LatestMeetingCard extends ConsumerWidget {
  const _LatestMeetingCard({required this.meeting});
  final Meeting meeting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final glass = Glass.of(context);
    final summary = ref.watch(summaryControllerProvider(meeting.id)).summary;
    final points = [
      ...?summary?.keyPoints,
      if (summary?.keyPoints.isEmpty ?? true) ...?summary?.decisions,
    ].take(3).toList();
    final overview = summary?.overview.trim() ?? '';

    void open(MeetingTab tab) =>
        context.push(Routes.meeting(meeting.id, tab: tab));

    return GlassCard(
      radius: 26,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      onTap: () => open(MeetingTab.transcript),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: glass.accentTint,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('最近一場',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_meta(meeting),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13, color: scheme.onSurfaceVariant)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(meeting.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, height: 1.35)),
          if (points.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final p in points)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 8, right: 8),
                      child: CircleAvatar(
                          radius: 2.5, backgroundColor: scheme.primary),
                    ),
                    Expanded(
                      child: Text(p,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, height: 1.5)),
                    ),
                  ],
                ),
              ),
          ] else if (overview.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(overview,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 14, height: 1.5)),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                  child: _PillButton(
                      label: '逐字稿',
                      onTap: () => open(MeetingTab.transcript))),
              const SizedBox(width: 8),
              Expanded(
                  child: _PillButton(
                      label: '摘要', onTap: () => open(MeetingTab.summary))),
              const SizedBox(width: 8),
              Expanded(
                child: _PillButton(
                  label: '問助理',
                  icon: Icons.auto_awesome_rounded,
                  primary: true,
                  onTap: () => open(MeetingTab.assistant),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.onTap,
    this.icon,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = primary ? scheme.onPrimary : scheme.onSurface;
    return Material(
      color: primary
          ? scheme.primary
          : (dark ? const Color(0x1FFFFFFF) : const Color(0xCCFFFFFF)),
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 5),
              ],
              Text(label,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 卡片上的時間與長度;處理中就說處理到哪。
String _meta(Meeting m) {
  final parts = [
    Formatters.relativeDay(m.createdAt),
    if (m.durationSec != null) Formatters.durationSeconds(m.durationSec),
  ];
  return parts.join(' · ');
}

class _MeetingCard extends StatelessWidget {
  const _MeetingCard(
      {required this.meeting, required this.onTap, required this.onDelete});

  final Meeting meeting;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final busy = meeting.status == MeetingStatus.uploading ||
        meeting.status == MeetingStatus.transcribing ||
        meeting.status == MeetingStatus.processing;
    final failed = meeting.status == MeetingStatus.error;
    return Dismissible(
      key: ValueKey(meeting.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: scheme.error.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppStyle.rLg),
        ),
        child: Icon(Icons.delete_outline_rounded, color: scheme.error),
      ),
      confirmDismiss: (_) => _confirm(context),
      onDismissed: (_) => onDelete(),
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
        child: Row(
          children: [
            _Leading(busy: busy, failed: failed),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(meeting.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    busy || failed
                        ? '${meeting.status.label}${busy ? '…' : ''}'
                        : [
                            _meta(meeting),
                            if (meeting.hasSummary) '有摘要',
                          ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: failed
                          ? scheme.error
                          : (busy ? scheme.primary : scheme.onSurfaceVariant),
                      fontWeight: busy ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                  if (meeting.tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final t in meeting.tags.take(3)) _TagPill(t),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: scheme.outline),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirm(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('刪除會議'),
        content: Text(
            '確定刪除「${meeting.title}」?\n逐字稿、摘要與檢索索引會從 server 刪除,手機上的錄音檔也會一併刪除,無法復原。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消')),
          FilledButton.tonal(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('刪除')),
        ],
      ),
    );
    return ok ?? false;
  }
}

/// 會議卡片左邊的圖示:聲波 / 處理中 / 失敗。
class _Leading extends StatelessWidget {
  const _Leading({required this.busy, required this.failed});
  final bool busy;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: failed
            ? scheme.error.withValues(alpha: 0.12)
            : Glass.of(context).accentTint,
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: busy
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2.2, color: scheme.primary),
            )
          : Icon(
              failed ? Icons.error_outline_rounded : Icons.graphic_eq_rounded,
              color: failed ? scheme.error : scheme.primary,
              size: 22,
            ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: dark ? const Color(0x1AFFFFFF) : const Color(0xCCFFFFFF),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 12, color: Theme.of(context).colorScheme.onSurface)),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandWave(size: 64),
            const SizedBox(height: 24),
            Text('尚無會議紀錄',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text('點右下角開始你的第一場錄音',
                style: TextStyle(color: scheme.outline)),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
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
            const Icon(Icons.cloud_off_rounded, size: 56),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.tonal(onPressed: onRetry, child: const Text('重試')),
          ],
        ),
      ),
    );
  }
}
