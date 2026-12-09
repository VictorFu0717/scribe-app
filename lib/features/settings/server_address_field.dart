import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../providers/settings_controller.dart';

/// 設定頁的 Server 位址:常用位址直接從下拉選單挑,其他的選「自行填寫」再輸入。
class ServerAddressField extends ConsumerStatefulWidget {
  const ServerAddressField({super.key});

  @override
  ConsumerState<ServerAddressField> createState() => _ServerAddressFieldState();
}

class _ServerAddressFieldState extends ConsumerState<ServerAddressField> {
  /// 下拉選單裡「自行填寫」那一項的值。
  static const _custom = '';

  late final TextEditingController _ctrl;
  late bool _customMode;

  @override
  void initState() {
    super.initState();
    final url = ref.read(settingsProvider).baseUrl;
    _customMode = _preset(url) == null;
    _ctrl = TextEditingController(text: url);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  /// [url] 對應到哪個常用位址(結尾多一個 / 也算同一個);都不是回 null。
  static String? _preset(String url) {
    var u = url.trim();
    if (u.endsWith('/')) u = u.substring(0, u.length - 1);
    return AppConfig.serverPresets.contains(u) ? u : null;
  }

  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  void _pick(String? value) {
    if (value == null) return;
    if (value == _custom) {
      setState(() => _customMode = true);
      return;
    }
    setState(() => _customMode = false);
    ref.read(settingsProvider.notifier).setBaseUrl(value);
    _toast('已切換到 $value');
  }

  void _saveCustom() {
    final url = _ctrl.text.trim();
    if (url.isEmpty) {
      _toast('請輸入 Server 位址');
      return;
    }
    ref.read(settingsProvider.notifier).setBaseUrl(url);
    // 填的剛好是常用位址:下拉選單直接顯示那一項
    setState(() => _customMode = _preset(url) == null);
    _toast('已更新 Server 位址');
  }

  @override
  Widget build(BuildContext context) {
    final url = ref.watch(settingsProvider).baseUrl;
    final selected = _customMode ? _custom : (_preset(url) ?? _custom);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          // 選項由程式切換時(例如自行填寫的剛好是常用位址)重建,才會顯示新的選項
          key: ValueKey(selected),
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Server 位址',
            prefixIcon: Icon(Icons.dns_outlined),
          ),
          items: [
            for (final p in AppConfig.serverPresets)
              DropdownMenuItem(
                value: p,
                child: Text(p == AppConfig.defaultApiBaseUrl ? '$p(預設)' : p),
              ),
            const DropdownMenuItem(value: _custom, child: Text('自行填寫…')),
          ],
          onChanged: _pick,
        ),
        if (_customMode) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: '自行填寫的位址',
              hintText: 'http://192.168.x.x:8005',
              suffixIcon: IconButton(
                tooltip: '儲存',
                icon: const Icon(Icons.check),
                onPressed: _saveCustom,
              ),
            ),
            onSubmitted: (_) => _saveCustom(),
          ),
        ],
      ],
    );
  }
}
