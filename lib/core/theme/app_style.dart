import 'package:flutter/material.dart';

import 'glass.dart';

/// 設計系統:圓角、間距等視覺 token。顏色與玻璃材質見 [Glass]。
class AppStyle {
  AppStyle._();

  // ── 圓角 ──
  static const double rSm = 12;
  static const double rMd = 16;
  static const double rLg = 22;
  static const double rXl = 28;

  // ── 間距 ──
  static const double gap = 16;

  /// 主色(淺色模式)。深色模式用較亮的 [accentDark],實際取用請走 colorScheme.primary。
  static const accent = Color(0xFF4B49C8);
  static const accentDark = Color(0xFF9E9CFF);
}

/// 漸層。
///
/// 改版後整個 App 只用單一主色、不再用彩色漸層(那是「AI 生成感」的主因)。
/// 這裡保留給少數裝飾性元素,兩端是同色系的深淺,看起來接近實色。
class AppGradients {
  AppGradients._();

  /// 主色。
  static const brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5654D6), Color(0xFF4B49C8)],
  );

  /// 錄音紅(實色)。
  static const record = LinearGradient(
    colors: [Color(0xFFE5262B), Color(0xFFE5262B)],
  );

  /// 強調(AI 元素)—— 與主色相同,不再另用一組青藍色。
  static const accent = brand;
}

/// 陰影。
class AppShadows {
  AppShadows._();

  /// 卡片的柔和陰影(與玻璃卡片一致)。
  static List<BoxShadow> soft(BuildContext context) => Glass.of(context).cardShadow;

  /// 主要按鈕下的淡淡色光。
  static List<BoxShadow> glow(Color color, {double strength = 0.3}) => [
        BoxShadow(
          color: color.withValues(alpha: strength * 0.8),
          blurRadius: 20,
          offset: const Offset(0, 6),
        ),
      ];
}
