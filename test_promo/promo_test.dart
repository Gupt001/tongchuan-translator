// 生成宣传视频用的 App 画面（不属于正式测试）。运行：
//   flutter test test_promo --update-goldens
// 输出到 test_promo/frames/
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zh_th_translator/languages.dart';
import 'package:zh_th_translator/models.dart';
import 'package:zh_th_translator/pages/conversation_page.dart';
import 'package:zh_th_translator/pages/home_shell.dart';
import 'package:zh_th_translator/pages/me_page.dart';
import 'package:zh_th_translator/pages/photo_page.dart';
import 'package:zh_th_translator/pages/text_page.dart';
import 'package:zh_th_translator/services/llm_client.dart';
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

const _fallback = ['ThaiShot', 'SymShot'];

ThemeData _theme(Brightness b) {
  final base = buildTheme(b);
  return base.copyWith(
    textTheme: base.textTheme
        .apply(fontFamily: 'Shot', fontFamilyFallback: _fallback),
    appBarTheme: base.appBarTheme.copyWith(
        titleTextStyle: base.appBarTheme.titleTextStyle
            ?.copyWith(fontFamily: 'Shot', fontFamilyFallback: _fallback)),
  );
}

Utterance _u(String id, String from, String to, String src, String dst,
    {bool done = true}) {
  return Utterance(id: id, from: languageByCode(from), to: languageByCode(to))
    ..source = src
    ..sourceDone = true
    ..translation = dst
    ..translationDone = done;
}

final _dialog = [
  _u('1', 'zh', 'th', '你好，请问去机场怎么走？',
      'สวัสดีครับ ขอถามหน่อยครับ ไปสนามบินยังไงครับ'),
  _u('2', 'th', 'zh', 'ไปทางนี้ครับ นั่งรถไฟฟ้าสะดวกที่สุด', '往这边走，坐轻轨最方便。'),
  _u('3', 'zh', 'th', '大概要多长时间？', 'ใช้เวลาประมาณเท่าไหร่ครับ'),
  _u('4', 'th', 'zh', 'ประมาณสามสิบนาทีครับ', '大约三十分钟。'),
];

final _prefs = <String, Object>{
  'languagesChosen': true,
  'providers': jsonEncode({
    'aliyun': {'apiKey': 'sk-demo'},
    'zhipu': {'apiKey': 'demo'},
  }),
  'textFrom': 'zh',
  'textTo': 'th',
  'textHistory': [
    jsonEncode({
      'src': '这道菜辣吗？可以少放点辣椒吗？',
      'dst': 'อาหารจานนี้เผ็ดไหมครับ ใส่พริกน้อยหน่อยได้ไหมครับ',
      'to': 'th',
    }),
  ],
};

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget Function() home, {
  Brightness brightness = Brightness.light,
  Size size = const Size(1080, 2280),
  double dpr = 2.75,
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
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = dpr;
  SharedPreferences.setMockInitialValues(_prefs);
  AppSettings.instance = await AppSettings.load();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _theme(brightness),
    home: home(),
  ));
  await tester.pump(const Duration(milliseconds: 300));
  if (act != null) await act(tester);
  await tester.pump(const Duration(milliseconds: 700));
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('frames/$name.png'));
}

/// 拍照翻译用的“泰文菜单”照片
class _Menu extends StatelessWidget {
  const _Menu();

  @override
  Widget build(BuildContext context) {
    const thai = TextStyle(fontFamily: 'ThaiShot', color: Color(0xFF3B2A1A));
    Widget row(String name, String price) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Text(name, style: thai.copyWith(fontSize: 34, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(price, style: thai.copyWith(fontSize: 30)),
          ]),
        );
    return Material(child: Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF6B4226), Color(0xFF3E2414)],
        ),
      ),
      alignment: Alignment.center,
      child: Transform.rotate(
        angle: -0.04,
        child: Container(
          width: 600,
          padding: const EdgeInsets.fromLTRB(44, 30, 44, 30),
          decoration: BoxDecoration(
            color: const Color(0xFFFBF3E2),
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 30, offset: Offset(0, 14)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('เมนูอาหาร',
                  style: thai.copyWith(
                      fontSize: 44,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFB45309))),
              const Divider(color: Color(0xFFD6C3A0), thickness: 2, height: 30),
              row('ต้มยำกุ้ง', '120 บาท'),
              row('ผัดไทย', '80 บาท'),
              row('ข้าวเหนียวมะม่วง', '90 บาท'),
            ],
          ),
        ),
      ),
    ));
  }
}

Uint8List? _menuBytes;

Future<void> _precacheMenu(WidgetTester t) async {
  final ctx = t.element(find.byType(PhotoPage));
  await t.runAsync(() => precacheImage(MemoryImage(_menuBytes!), ctx));
  await t.pump();
}

void main() {
  setUpAll(() async {
    _mockPlugins();
    await _font('Shot', [
      r'C:\Windows\Fonts\Deng.ttf',
      r'C:\Windows\Fonts\Dengb.ttf',
    ]);
    await _font('ThaiShot',
        [r'C:\Windows\Fonts\tahoma.ttf', r'C:\Windows\Fonts\tahomabd.ttf']);
    await _font('SymShot', [r'C:\Windows\Fonts\seguisym.ttf']);
    await _font('Roboto', [r'C:\Windows\Fonts\Deng.ttf', r'C:\Windows\Fonts\Dengb.ttf']);
    await _font('MaterialIcons', [
      r'C:\dev\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf'
    ]);
  });

  testWidgets('menu', (t) => _shot(t, 'menu', () => const _Menu(),
      size: const Size(1600, 1200), dpr: 2));

  testWidgets('conv_empty', (t) => _shot(t, 'conv_empty', () => const HomeShell()));

  testWidgets('conv_listen', (t) => _shot(
      t,
      'conv_listen',
      () => HomeShell(debugPages: [
            ConversationPage(
              demoItems: [
                _u('1', 'zh', 'th', '你好，请问去机场怎么走？', 'สวัสดีครับ ขอถาม',
                    done: false),
              ],
              demoActive: languageByCode('zh'),
            ),
            const TextPage(),
            const PhotoPage(),
            const MePage(),
          ])));

  testWidgets('conv_full', (t) => _shot(
      t,
      'conv_full',
      () => HomeShell(debugPages: [
            ConversationPage(demoItems: _dialog),
            const TextPage(),
            const PhotoPage(),
            const MePage(),
          ])));

  testWidgets('conv_dark', (t) => _shot(
      t,
      'conv_dark',
      brightness: Brightness.dark,
      () => HomeShell(debugPages: [
            ConversationPage(demoItems: _dialog),
            const TextPage(),
            const PhotoPage(),
            const MePage(),
          ])));

  testWidgets('text_result', (t) => _shot(
        t,
        'text_result',
        () => const HomeShell(initialIndex: 1),
        act: (t) async {
          await t.tap(find.text('这道菜辣吗？可以少放点辣椒吗？').last);
          await t.pump(const Duration(milliseconds: 300));
        },
      ));

  testWidgets('photo_result', (t) async {
    _menuBytes = File('test_promo/frames/menu.png').readAsBytesSync();
    await _shot(
      t,
      'photo_result',
      () => HomeShell(initialIndex: 2, debugPages: [
        const ConversationPage(),
        const TextPage(),
        PhotoPage(
          demoImage: _menuBytes,
          demoResult: PhotoResult(
            'เมนูอาหาร\nต้มยำกุ้ง 120 บาท\nผัดไทย 80 บาท\nข้าวเหนียวมะม่วง 90 บาท',
            '菜单\n冬阴功虾汤 120 泰铢\n泰式炒河粉 80 泰铢\n芒果糯米饭 90 泰铢',
          ),
        ),
        const MePage(),
      ]),
      act: _precacheMenu,
    );
  });

  testWidgets('language', (t) => _shot(
        t,
        'language',
        () => const HomeShell(),
        act: (t) async {
          await t.tap(find.byIcon(Icons.expand_more_rounded).first);
          await t.pump(const Duration(milliseconds: 600));
        },
      ));

  testWidgets('pricing', (t) => _shot(
        t,
        'pricing',
        () => const HomeShell(initialIndex: 3),
        act: (t) async {
          await t.tap(find.text('费用对比'));
          await t.pump(const Duration(milliseconds: 600));
        },
      ));

  testWidgets('me', (t) => _shot(t, 'me', () => const HomeShell(initialIndex: 3)));
}
