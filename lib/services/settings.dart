import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../languages.dart';
import 'providers.dart';

/// 某个服务商的用户配置
class ProviderConfig {
  ProviderConfig({
    this.apiKey = '',
    this.textModel = '',
    this.visionModel = '',
    this.baseUrl = '',
  });

  String apiKey;

  /// 留空表示使用该服务商的默认模型
  String textModel;
  String visionModel;

  /// 只有“自定义”服务商需要填
  String baseUrl;

  Map<String, dynamic> toJson() => {
        'apiKey': apiKey,
        'textModel': textModel,
        'visionModel': visionModel,
        'baseUrl': baseUrl,
      };

  factory ProviderConfig.fromJson(Map j) => ProviderConfig(
        apiKey: '${j['apiKey'] ?? ''}',
        textModel: '${j['textModel'] ?? ''}',
        visionModel: '${j['visionModel'] ?? ''}',
        baseUrl: '${j['baseUrl'] ?? ''}',
      );
}

/// 全部用户设置（全 App 共用一个实例：AppSettings.instance）。
class AppSettings extends ChangeNotifier {
  AppSettings({
    String apiKey = '',
    this.wsUrl = defaultWsUrl,
    this.voice = '',
    this.myLangCode = 'zh',
    this.otherLangCode = 'th',
    this.languagesChosen = false,
    this.speakAloud = true,
    Map<String, String>? glossaries,
    Map<String, ProviderConfig>? providers,
    this.textProviderId = 'aliyun',
    this.visionProviderId = 'aliyun',
    this.textFromCode = 'auto',
    this.textToCode = 'th',
    this.photoToCode = 'zh',
  })  : glossaries = glossaries ?? {},
        providers = providers ?? {} {
    if (apiKey.isNotEmpty) this.apiKey = apiKey;
  }

  static late AppSettings instance;

  /// 北京地域的实时接口地址（已用真实 Key 验证可用）。
  static const defaultWsUrl = 'wss://dashscope.aliyuncs.com/api-ws/v1/realtime';

  /// 实时音视频翻译模型
  static const model = 'qwen3.5-livetranslate-flash-realtime';

  // ---------------- 同传（阿里云百炼实时语音） ----------------

  String wsUrl;

  /// 译文朗读音色，留空用模型默认音色（Tina）
  String voice;

  String myLangCode;
  String otherLangCode;
  bool languagesChosen;
  bool speakAloud;

  /// 每组语言对各自的专有词表，key 为 "我的语言_对方语言"
  final Map<String, String> glossaries;

  /// 同传使用阿里云百炼的 Key
  String get apiKey => config('aliyun').apiKey;
  set apiKey(String v) => config('aliyun').apiKey = v.trim();

  Language get myLang => languageByCode(myLangCode, fallback: 'zh');
  Language get otherLang => languageByCode(otherLangCode, fallback: 'th');

  String get _pairKey => '${myLang.code}_${otherLang.code}';
  String get glossary => glossaries[_pairKey] ?? '';
  set glossary(String v) => glossaries[_pairKey] = v;

  /// 解析当前词表：我的语言 → 对方语言
  Map<String, String> get glossaryMineToOther {
    final out = <String, String>{};
    for (final line in glossary.split('\n')) {
      final i = line.indexOf('=');
      if (i <= 0) continue;
      final a = line.substring(0, i).trim();
      final b = line.substring(i + 1).trim();
      if (a.isNotEmpty && b.isNotEmpty) out[a] = b;
    }
    return out;
  }

  String get connectUrl {
    final base = wsUrl.trim().isEmpty ? defaultWsUrl : wsUrl.trim();
    if (base.contains('model=')) return base;
    final sep = base.contains('?') ? '&' : '?';
    return '$base${sep}model=$model';
  }

  // ---------------- 多家大模型（打字 / 拍照翻译） ----------------

  final Map<String, ProviderConfig> providers;
  String textProviderId;
  String visionProviderId;

  ProviderConfig config(String id) =>
      providers.putIfAbsent(id, () => ProviderConfig());

  bool isConfigured(String id) {
    final c = providers[id];
    if (c == null || c.apiKey.trim().isEmpty) return false;
    if (id == 'custom') {
      return c.baseUrl.trim().isNotEmpty && c.textModel.trim().isNotEmpty;
    }
    return true;
  }

  String textModelFor(String id) {
    final m = config(id).textModel.trim();
    return m.isNotEmpty ? m : providerById(id).defaultText;
  }

  String visionModelFor(String id) {
    final m = config(id).visionModel.trim();
    if (m.isNotEmpty) return m;
    final d = providerById(id).defaultVision ?? '';
    return d.isNotEmpty ? d : textModelFor(id);
  }

  // ---------------- 打字 / 拍照翻译的语言 ----------------

  /// 'auto' 表示自动识别
  String textFromCode;
  String textToCode;
  String photoToCode;

  // ---------------- 读写 ----------------

  static Future<AppSettings> load() async {
    final p = await SharedPreferences.getInstance();

    final glossaries = <String, String>{};
    final raw = p.getString('glossaries');
    if (raw != null) {
      try {
        (jsonDecode(raw) as Map).forEach((k, v) => glossaries['$k'] = '$v');
      } catch (_) {}
    }
    final old = p.getString('glossary'); // 1.0 版
    if (old != null && old.isNotEmpty) glossaries.putIfAbsent('zh_th', () => old);

    final providers = <String, ProviderConfig>{};
    final rawP = p.getString('providers');
    if (rawP != null) {
      try {
        (jsonDecode(rawP) as Map).forEach((k, v) {
          if (v is Map) providers['$k'] = ProviderConfig.fromJson(v);
        });
      } catch (_) {}
    }
    // 1.0 / 1.1 版只有一个阿里云 Key
    final oldKey = p.getString('apiKey') ?? '';
    if (oldKey.isNotEmpty) {
      final c = providers.putIfAbsent('aliyun', () => ProviderConfig());
      if (c.apiKey.isEmpty) c.apiKey = oldKey;
    }

    return AppSettings(
      wsUrl: p.getString('wsUrl') ?? defaultWsUrl,
      voice: p.getString('voice') ?? '',
      myLangCode: p.getString('myLang') ?? 'zh',
      otherLangCode: p.getString('otherLang') ?? 'th',
      languagesChosen: p.getBool('languagesChosen') ?? false,
      speakAloud: p.getBool('speakAloud') ?? true,
      glossaries: glossaries,
      providers: providers,
      textProviderId: p.getString('textProvider') ?? 'aliyun',
      visionProviderId: p.getString('visionProvider') ?? 'aliyun',
      textFromCode: p.getString('textFrom') ?? 'auto',
      textToCode: p.getString('textTo') ?? 'th',
      photoToCode: p.getString('photoTo') ?? 'zh',
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('wsUrl', wsUrl.trim());
    await p.setString('voice', voice.trim());
    await p.setString('myLang', myLangCode);
    await p.setString('otherLang', otherLangCode);
    await p.setBool('languagesChosen', languagesChosen);
    await p.setBool('speakAloud', speakAloud);
    glossaries.removeWhere((_, v) => v.trim().isEmpty);
    await p.setString('glossaries', jsonEncode(glossaries));
    await p.remove('glossary');
    await p.setString('providers',
        jsonEncode(providers.map((k, v) => MapEntry(k, v.toJson()))));
    await p.remove('apiKey');
    await p.setString('textProvider', textProviderId);
    await p.setString('visionProvider', visionProviderId);
    await p.setString('textFrom', textFromCode);
    await p.setString('textTo', textToCode);
    await p.setString('photoTo', photoToCode);
    notifyListeners();
  }
}
