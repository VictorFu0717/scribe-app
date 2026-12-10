import 'package:flutter/material.dart';

import '../core/theme/app_style.dart';
import '../core/theme/glass.dart';

/// 卡片:玻璃樣式(見 [GlassCard]),統一圓角。全 App 的內容卡片都走這個。
class SoftCard extends StatelessWidget {
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.radius = AppStyle.rLg,
    this.color,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) => GlassCard(
        padding: padding,
        onTap: onTap,
        radius: radius,
        color: color,
        child: child,
      );
}
