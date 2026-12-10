import 'dart:ui';

import 'package:flutter/material.dart';

/// 液態玻璃(iOS 26 風格)的視覺 token,淺/深色各一組。用 [Glass.of] 取得。
///
/// 畫面 = 柔光背景([AmbientBackground])+ 半透明的玻璃卡片([GlassCard])
/// + 浮動的模糊玻璃元件([GlassChrome]:分頁列、浮動按鈕)。顏色只有一個主色,
/// 紅色只留給錄音。
@immutable
class Glass extends ThemeExtension<Glass> {
  const Glass({
    required this.base,
    required this.blobs,
    required this.fill,
    required this.chrome,
    required this.border,
    required this.shadow,
    required this.accentTint,
    required this.record,
  });

  /// 背景底色(柔光底下那層)。
  final Color base;

  /// 背景的三團柔光:左上、右側、左下。
  final List<Color> blobs;

  /// 內容卡片的半透明填色。不做背景模糊 —— 清單一長串都模糊會很耗效能,
  /// 而背景本身已經是柔光,半透明就有玻璃感。
  final Color fill;

  /// 浮動元件的填色,搭配背景模糊。
  final Color chrome;

  final Color border;
  final Color shadow;

  /// 主色的淡色底(圖示底、本場熱詞、選取中的分頁)。
  final Color accentTint;

  /// 錄音紅:只給錄音相關的按鈕用。
  final Color record;

  static const light = Glass(
    base: Color(0xFFEEF0F8),
    blobs: [Color(0xFFC9C1FF), Color(0xFFA9DCFF), Color(0xFFFFD2C4)],
    fill: Color(0x9EFFFFFF), // 白 62%
    chrome: Color(0x99FFFFFF), // 白 60%
    border: Color(0xD9FFFFFF), // 白 85%
    shadow: Color(0x1A3C3C6E),
    accentTint: Color(0x215E5CE6),
    record: Color(0xFFE5262B),
  );

  static const dark = Glass(
    base: Color(0xFF0B0B12),
    blobs: [Color(0xFF3D3393), Color(0xFF0F4C6E), Color(0xFF5C2A3D)],
    fill: Color(0xA61E1E2A),
    chrome: Color(0xB3262634),
    border: Color(0x1FFFFFFF),
    shadow: Color(0x59000000),
    accentTint: Color(0x299E9CFF),
    record: Color(0xFFFF453A),
  );

  static Glass of(BuildContext context) =>
      Theme.of(context).extension<Glass>() ?? light;

  @override
  Glass copyWith({
    Color? base,
    List<Color>? blobs,
    Color? fill,
    Color? chrome,
    Color? border,
    Color? shadow,
    Color? accentTint,
    Color? record,
  }) =>
      Glass(
        base: base ?? this.base,
        blobs: blobs ?? this.blobs,
        fill: fill ?? this.fill,
        chrome: chrome ?? this.chrome,
        border: border ?? this.border,
        shadow: shadow ?? this.shadow,
        accentTint: accentTint ?? this.accentTint,
        record: record ?? this.record,
      );

  @override
  Glass lerp(Glass? other, double t) => t < 0.5 || other == null ? this : other;

  /// 卡片的陰影(淺色柔和、深色較重)。
  List<BoxShadow> get cardShadow =>
      [BoxShadow(color: shadow, blurRadius: 24, offset: const Offset(0, 6))];
}

/// 柔光背景:底色 + 三團淡淡的色光。每個頁面最外層包一層(見 app_router)。
///
/// 用放射漸層畫,不用即時模糊,捲動時不必重算。
class AmbientBackground extends StatelessWidget {
  const AmbientBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _AmbientPainter(Glass.of(context)),
      isComplex: true,
      child: RepaintBoundary(child: child),
    );
  }
}

class _AmbientPainter extends CustomPainter {
  _AmbientPainter(this.glass);
  final Glass glass;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = glass.base);
    final w = size.width, h = size.height;
    void blob(Offset center, double radius, Color color) {
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(colors: [
            color.withValues(alpha: 0.9),
            color.withValues(alpha: 0),
          ]).createShader(rect),
      );
    }

    blob(Offset(w * 0.05, h * 0.06), w * 0.8, glass.blobs[0]);
    blob(Offset(w * 1.0, h * 0.45), w * 0.75, glass.blobs[1]);
    blob(Offset(w * 0.1, h * 0.95), w * 0.7, glass.blobs[2]);
  }

  @override
  bool shouldRepaint(_AmbientPainter old) => old.glass != glass;
}

/// 玻璃卡片:半透明填色 + 亮邊 + 柔和陰影。內容區塊用這個。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.onTap,
    this.color,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final VoidCallback? onTap;

  /// 換掉預設的半透明填色(例如淡色的摘要區塊)。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final g = Glass.of(context);
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? g.fill,
        borderRadius: shape,
        border: Border.all(color: g.border),
        boxShadow: g.cardShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: shape,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// 浮動的模糊玻璃(分頁列、浮動按鈕、浮動輸入列)。只用在少數浮在內容上的元件。
class GlassChrome extends StatelessWidget {
  const GlassChrome({
    super.key,
    required this.child,
    this.radius = 999,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final g = Glass.of(context);
    final shape = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        boxShadow: [
          BoxShadow(
              color: g.shadow, blurRadius: 28, offset: const Offset(0, 8)),
        ],
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: g.chrome,
              borderRadius: shape,
              border: Border.all(color: g.border),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// 圓形的玻璃圖示按鈕(返回、上傳等)。
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// 圖示顏色;預設為主要文字色。
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return GlassChrome(
      child: SizedBox(
        width: 44,
        height: 44,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          iconSize: 21,
          color: color ?? Theme.of(context).colorScheme.onSurface,
          icon: Icon(icon),
        ),
      ),
    );
  }
}

/// 推入新頁面(Navigator.push 用)。頁面是透明的,柔光背景要跟著頁面一起滑進來,
/// 否則轉場時會透出底下的頁面,轉完則是一片黑。
Route<T> glassPageRoute<T>(WidgetBuilder builder) => MaterialPageRoute<T>(
      builder: (context) => AmbientBackground(child: builder(context)),
    );
