import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meeting_assistant/features/settings/server_address_field.dart';
import 'package:meeting_assistant/providers/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _lan = 'http://192.168.0.93:8005';
const _remote = 'http://100.101.209.73:8005';

Future<ProviderContainer> _container(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  final c = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(p)]);
  addTearDown(c.dispose);
  return c;
}

Future<ProviderContainer> _pump(
    WidgetTester tester, Map<String, Object> prefs) async {
  final c = await _container(prefs);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: c,
    child: const MaterialApp(
      home: Scaffold(body: ServerAddressField()),
    ),
  ));
  return c;
}

void main() {
  group('預設位址', () {
    test('沒設定過就用 192.168.0.93', () async {
      final c = await _container({});
      expect(c.read(settingsProvider).baseUrl, _lan);
    });

    test('存著舊版預設位址的視同沒設定過,不會更新後連不上', () async {
      final c = await _container(
          {'settings.base_url': 'http://100.68.0.81:8005'});
      expect(c.read(settingsProvider).baseUrl, _lan);
    });

    test('自己填過的位址照樣保留', () async {
      final c = await _container({'settings.base_url': 'http://10.0.0.5:9000'});
      expect(c.read(settingsProvider).baseUrl, 'http://10.0.0.5:9000');
    });
  });

  testWidgets('下拉選單:預設選 192.168.0.93,可切到 100.101.209.73', (tester) async {
    final c = await _pump(tester, {});
    expect(find.text('$_lan(預設)'), findsOneWidget);
    expect(find.byType(TextField), findsNothing, reason: '選常用位址時不需要輸入框');

    await tester.tap(find.text('$_lan(預設)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(_remote).last);
    await tester.pumpAndSettle();

    expect(c.read(settingsProvider).baseUrl, _remote);
    final prefs = c.read(sharedPreferencesProvider);
    expect(prefs.getString('settings.base_url'), _remote, reason: '重開 App 要記得');
  });

  testWidgets('自行填寫:選了才出現輸入框,按儲存才生效', (tester) async {
    final c = await _pump(tester, {});
    await tester.tap(find.text('$_lan(預設)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自行填寫…').last);
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' http://10.0.0.5:9000 ');
    expect(c.read(settingsProvider).baseUrl, _lan, reason: '還沒按儲存');

    await tester.tap(find.byTooltip('儲存'));
    await tester.pumpAndSettle();
    expect(c.read(settingsProvider).baseUrl, 'http://10.0.0.5:9000');
  });

  testWidgets('存著自訂位址時,打開就是「自行填寫」並帶出該位址', (tester) async {
    await _pump(tester, {'settings.base_url': 'http://10.0.0.5:9000'});
    expect(find.text('自行填寫…'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'http://10.0.0.5:9000'), findsOneWidget);
  });

  testWidgets('自行填寫的剛好是常用位址,下拉選單就直接顯示那一項', (tester) async {
    await _pump(tester, {'settings.base_url': 'http://10.0.0.5:9000'});
    await tester.enterText(find.byType(TextField), '$_remote/');
    await tester.tap(find.byTooltip('儲存'));
    await tester.pumpAndSettle();

    expect(find.text(_remote), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });
}
