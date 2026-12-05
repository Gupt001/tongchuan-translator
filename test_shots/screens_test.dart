// 生成各页面截图（不属于正式测试）。运行：
//   flutter test test_shots --update-goldens
// 截图输出到 test_shots/shots/
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zh_th_translator/pages/home_shell.dart';
import 'package:zh_th_translator/services/settings.dart';
import 'package:zh_th_translator/theme.dart';

Future<void> _font(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await loader.load();
}

void _mockPlugins() {
  final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final ch in [
    'com.llfbandit.record/messages',
    'xyz.luan/audioplayers',
    'xyz.luan/audioplayers.global',
    'flutter_tts',
    'plugins.flutter.io/image_picker',
  ]) {
    m.setMockMethodCallHandler(MethodChannel(ch), (_) async => null);
  }
}

Future<void> _shot(
  WidgetTester tester,
  String name, {
  int tab = 0,
  Map<String, Object> prefs = const {},
  Brightness brightness = Brightness.light,
  Future<void> Function(WidgetTester)? act,
}) async {
  final origOnError = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.exception is MissingPluginException) return;
    origOnError?.call(d);
  };
  addTearDown(() {
    FlutterError.onError = origOnError;
    debugDisableShadows = true;
  });
  debugDisableShadows = false;
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 2.75;
  SharedPreferences.setMockInitialValues({
    'languagesChosen': true,
    ...prefs,
  });
  AppSettings.instance = await AppSettings.load();
  final base = buildTheme(brightness);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: base.copyWith(
        textTheme: base.textTheme.apply(fontFamily: 'Shot', fontFamilyFallback: ['ThaiShot']),
        appBarTheme: base.appBarTheme.copyWith(
            titleTextStyle:
                base.appBarTheme.titleTextStyle?.copyWith(fontFamily: 'Shot'))),
    home: const HomeShell(),
  ));
  await tester.pump(const Duration(milliseconds: 300));
  if (tab != 0) {
    await tester.tap(find.byType(NavigationDestination).at(tab));
    await tester.pump(const Duration(milliseconds: 500));
  }
  if (act != null) await act(tester);
  await tester.runAsync(() => precacheImage(
      const AssetImage('assets/app_icon.png'),
      tester.element(find.byType(Scaffold).first)));
  await tester.pump(const Duration(milliseconds: 500));
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
}

void main() {
  setUpAll(() async {
    _mockPlugins();
    await _font('Shot', [
      r'C:\Windows\Fonts\Deng.ttf',
      r'C:\Windows\Fonts\Dengb.ttf',
      r'C:\Windows\Fonts\tahoma.ttf',
    ]);
    await _font('ThaiShot', [r'C:\Windows\Fonts\tahoma.ttf', r'C:\Windows\Fonts\tahomabd.ttf']);
    await _font('Roboto', [r'C:\Windows\Fonts\Deng.ttf', r'C:\Windows\Fonts\Dengb.ttf']);
    await _font('MaterialIcons', [
      r'C:\dev\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf'
    ]);
  });

  testWidgets('01 同传对话', (t) => _shot(t, '01_conversation'));
  testWidgets('02 打字翻译', (t) => _shot(t, '02_text', tab: 1));
  testWidgets('03 拍照翻译', (t) => _shot(t, '03_photo', tab: 2));
  testWidgets('04 我的', (t) => _shot(t, '04_me', tab: 3));
  testWidgets('05 同传对话 深色', (t) =>
      _shot(t, '05_conversation_dark', brightness: Brightness.dark));
  testWidgets('06 语言选择', (t) => _shot(t, '06_language', act: (t) async {
        await t.tap(find.byIcon(Icons.expand_more_rounded).first);
        await t.pump(const Duration(milliseconds: 600));
      }));
  testWidgets('07 服务商', (t) => _shot(t, '07_providers', tab: 3, act: (t) async {
        await t.tap(find.text('模型与 API Key'));
        await t.pump(const Duration(milliseconds: 600));
      }));
}
