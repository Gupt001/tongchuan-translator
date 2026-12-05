import 'package:flutter_test/flutter_test.dart';
import 'package:zh_th_translator/languages.dart';
import 'package:zh_th_translator/services/llm_client.dart';
import 'package:zh_th_translator/services/providers.dart';
import 'package:zh_th_translator/services/settings.dart';

void main() {
  test('语言表：60 种，29 种可朗读，代码不重复', () {
    expect(allLanguages.length, 60);
    expect(allLanguages.where((l) => l.audio).length, 29);
    expect(allLanguages.map((l) => l.code).toSet().length, 60);
  });

  test('按代码查语言，未知代码回退', () {
    expect(languageByCode('th').nameZh, '泰语');
    expect(languageByCode('xx').code, 'zh');
  });

  test('连接地址自动补 model 参数', () {
    final s = AppSettings(
        apiKey: 'k', wsUrl: AppSettings.defaultWsUrl, voice: '');
    expect(s.connectUrl,
        '${AppSettings.defaultWsUrl}?model=${AppSettings.model}');
  });

  test('拍照结果解析', () {
    final r = LlmClient.parsePhotoReply(
        '### ORIGINAL\nต้มยำกุ้ง 120\n### TRANSLATION\n冬阴功汤 120');
    expect(r.original, 'ต้มยำกุ้ง 120');
    expect(r.translation, '冬阴功汤 120');
    expect(LlmClient.parsePhotoReply('只有译文').translation, '只有译文');
  });

  test('服务商配置完整，费用估算正确', () {
    expect(providerDefs.map((p) => p.id).toSet().length, providerDefs.length);
    for (final p in providerDefs.where((p) => p.id != 'custom')) {
      expect(p.model(p.defaultText), isNotNull, reason: p.id);
      if (p.defaultVision != null) {
        expect(p.model(p.defaultVision!)?.vision, true, reason: p.id);
      }
    }
    final flash = providerById('aliyun').model('qwen-flash')!;
    expect(flash.costPer10kChars!, closeTo(0.02415, 1e-6));
    expect(providerById('zhipu').model('glm-4.7-flash')!.costPer10kChars, 0);
  });

  test('旧版阿里云 Key 归到阿里云服务商', () {
    final s = AppSettings(apiKey: 'sk-test');
    expect(s.config('aliyun').apiKey, 'sk-test');
    expect(s.isConfigured('aliyun'), true);
    expect(s.isConfigured('deepseek'), false);
  });

  test('词表按语言对分别保存', () {
    final s = AppSettings(apiKey: 'k', wsUrl: '', voice: '');
    s.glossary = '曼谷=กรุงเทพฯ\n无效行\n 张伟 = จางเหว่ย \n=空\n';
    expect(s.glossaryMineToOther, {'曼谷': 'กรุงเทพฯ', '张伟': 'จางเหว่ย'});

    s.otherLangCode = 'ja';
    expect(s.glossary, '');
    s.glossary = '东京=東京';
    s.otherLangCode = 'th';
    expect(s.glossaryMineToOther.length, 2);
  });
}
