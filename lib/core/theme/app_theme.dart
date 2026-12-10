import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_style.dart';
import 'glass.dart';

/// App 主題:液態玻璃(iOS 26 風格),支援淺/深色。
///
/// 頁面背景是柔光([AmbientBackground],由 app_router 包在每個頁面外層),所以
/// Scaffold 與 AppBar 都是透明的;對話框與底部面板則用不透明的底,文字才清楚。
class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final glass = isDark ? Glass.dark : Glass.light;
    final accent = isDark ? AppStyle.accentDark : AppStyle.accent;
    final text = isDark ? const Color(0xFFF2F2F7) : const Color(0xFF1C1C1E);
    // 次要文字:在玻璃卡片與柔光背景上都要有 4.5:1 以上的對比
    final secondary = isDark ? const Color(0xFFAEAEB2) : const Color(0xFF55555B);
    final sheet = isDark ? const Color(0xFF1C1C24) : Colors.white;

    final scheme = ColorScheme.fromSeed(
      seedColor: AppStyle.accent,
      brightness: brightness,
    ).copyWith(
      primary: accent,
      onPrimary: isDark ? const Color(0xFF16154A) : Colors.white,
      primaryContainer: glass.accentTint,
      onPrimaryContainer: accent,
      secondaryContainer: glass.accentTint,
      onSecondaryContainer: accent,
      surface: glass.base,
      onSurface: text,
      onSurfaceVariant: secondary,
      surfaceContainerLowest: sheet,
      surfaceContainerLow: sheet,
      surfaceContainer: isDark ? const Color(0xFF24242E) : const Color(0xFFF2F2F7),
      surfaceContainerHigh: isDark ? const Color(0xFF2C2C38) : const Color(0xFFEDEDF3),
      surfaceContainerHighest:
          isDark ? const Color(0xFF34343F) : const Color(0xFFE6E6EE),
      outline: isDark ? const Color(0xFF9A9AA2) : const Color(0xFF6C6C72),
      outlineVariant: isDark ? const Color(0xFF3A3A46) : const Color(0xFFD5D5DD),
      error: isDark ? const Color(0xFFFF6961) : const Color(0xFFD70015),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [glass],
      scaffoldBackgroundColor: Colors.transparent,
      canvasColor: sheet,
      splashFactory: InkSparkle.splashFactory,
      textTheme: _textTheme(text),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle:
            isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          color: text,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: glass.fill,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppStyle.rLg),
          side: BorderSide(color: glass.border),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      dividerTheme: DividerThemeData(
        color: isDark ? const Color(0x1FFFFFFF) : const Color(0x1F3C3C43),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0x33FFFFFF) : const Color(0xB3FFFFFF),
        hintStyle: TextStyle(color: scheme.outline),
        prefixIconColor: scheme.outline,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppStyle.rMd),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppStyle.rMd),
          borderSide: BorderSide(color: glass.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppStyle.rMd),
          borderSide: BorderSide(color: accent, width: 1.6),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      ),
      // 注意:minimumSize 的寬度是 **infinity**(Size.fromHeight 的語意),
      // 為的是讓表單的主要按鈕自動滿版。因此 FilledButton 只能放在寬度有界的
      // 位置(Column、AlertDialog.actions);直接放進 Row 會變成「強制無限寬」,
      // debug 版拋 assertion,**release 版不報錯但按鈕會被排到畫面外**
      // (實測發生過:編輯逐字稿的面板找不到「儲存」)。
      // 要放進 Row 就在該處自行覆寫 minimumSize。
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
              fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: 0.2),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const StadiumBorder(),
          side: BorderSide(color: scheme.outlineVariant),
          backgroundColor: glass.fill,
        ),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: glass.border),
        shape: const StadiumBorder(),
        backgroundColor: glass.fill,
        selectedColor: glass.accentTint,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? accent
                : (isDark ? const Color(0x52787880) : const Color(0x29787880))),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      // 分頁:玻璃膠囊裡的白色膠囊(iOS 分段控制)。外框由各頁面包 GlassChrome。
      tabBarTheme: TabBarThemeData(
        dividerColor: Colors.transparent,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: isDark ? const Color(0xFF3A3A48) : Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
                color: glass.shadow, blurRadius: 8, offset: const Offset(0, 2)),
          ],
        ),
        labelColor: text,
        unselectedLabelColor: secondary,
        labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        unselectedLabelStyle:
            const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        overlayColor: const WidgetStatePropertyAll(Colors.transparent),
        splashFactory: NoSplash.splashFactory,
      ),
      listTileTheme: const ListTileThemeData(
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppStyle.rMd)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppStyle.rXl)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: sheet,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(AppStyle.rXl)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: sheet,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppStyle.rMd)),
      ),
    );
  }

  static TextTheme _textTheme(Color color) {
    return TextTheme(
      displaySmall: TextStyle(
          color: color, fontWeight: FontWeight.w700, letterSpacing: -0.8),
      headlineMedium: TextStyle(
          color: color, fontWeight: FontWeight.w700, letterSpacing: -0.6),
      headlineSmall: TextStyle(
          color: color, fontWeight: FontWeight.w700, letterSpacing: -0.4),
      titleLarge: TextStyle(
          color: color, fontWeight: FontWeight.w700, letterSpacing: -0.3),
      titleMedium: TextStyle(
          color: color, fontWeight: FontWeight.w600, letterSpacing: -0.2),
      bodyLarge: TextStyle(color: color, height: 1.5),
      bodyMedium: TextStyle(color: color, height: 1.5),
    );
  }
}
