/// 阿里云百炼 qwen3.5-livetranslate-flash-realtime 支持的全部语言。
/// 来源：https://help.aliyun.com/zh/model-studio/qwen3-5-livetranslate-flash-realtime
/// 「支持的语种」表。所有语言都可作为源语言和目标语言；
/// audio=false 的语言作为目标语言时只能输出文字，不能语音朗读。
class Language {
  const Language(this.code, this.nameZh, this.nativeName,
      {this.audio = true, this.rtl = false});

  /// 接口使用的语言代码
  final String code;
  final String nameZh;

  /// 该语言自己的写法
  final String nativeName;

  /// 作为目标语言时能否输出语音
  final bool audio;

  /// 是否从右向左书写
  final bool rtl;

  @override
  bool operator ==(Object other) => other is Language && other.code == code;

  @override
  int get hashCode => code.hashCode;
}

const List<Language> allLanguages = [
  // ---- 支持语音朗读（29 种）----
  Language('zh', '中文', '中文'),
  Language('en', '英语', 'English'),
  Language('th', '泰语', 'ไทย'),
  Language('ja', '日语', '日本語'),
  Language('ko', '韩语', '한국어'),
  Language('vi', '越南语', 'Tiếng Việt'),
  Language('id', '印度尼西亚语', 'Bahasa Indonesia'),
  Language('ms', '马来语', 'Bahasa Melayu'),
  Language('fil', '菲律宾语', 'Filipino'),
  Language('ru', '俄语', 'Русский'),
  Language('fr', '法语', 'Français'),
  Language('de', '德语', 'Deutsch'),
  Language('es', '西班牙语', 'Español'),
  Language('pt', '葡萄牙语', 'Português'),
  Language('it', '意大利语', 'Italiano'),
  Language('ar', '阿拉伯语', 'العربية', rtl: true),
  Language('tr', '土耳其语', 'Türkçe'),
  Language('hi', '印地语', 'हिन्दी'),
  Language('ur', '乌尔都语', 'اردو', rtl: true),
  Language('fa', '波斯语', 'فارسی', rtl: true),
  Language('he', '希伯来语', 'עברית', rtl: true),
  Language('nl', '荷兰语', 'Nederlands'),
  Language('pl', '波兰语', 'Polski'),
  Language('cs', '捷克语', 'Čeština'),
  Language('sv', '瑞典语', 'Svenska'),
  Language('da', '丹麦语', 'Dansk'),
  Language('nb', '挪威语', 'Norsk'),
  Language('fi', '芬兰语', 'Suomi'),
  Language('is', '冰岛语', 'Íslenska'),

  // ---- 仅文字翻译（31 种）----
  Language('yue', '粤语', '粵語', audio: false),
  Language('el', '希腊语', 'Ελληνικά', audio: false),
  Language('uk', '乌克兰语', 'Українська', audio: false),
  Language('bn', '孟加拉语', 'বাংলা', audio: false),
  Language('ro', '罗马尼亚语', 'Română', audio: false),
  Language('hu', '匈牙利语', 'Magyar', audio: false),
  Language('bg', '保加利亚语', 'Български', audio: false),
  Language('hr', '克罗地亚语', 'Hrvatski', audio: false),
  Language('sk', '斯洛伐克语', 'Slovenčina', audio: false),
  Language('sl', '斯洛文尼亚语', 'Slovenščina', audio: false),
  Language('bs', '波斯尼亚语', 'Bosanski', audio: false),
  Language('mk', '马其顿语', 'Македонски', audio: false),
  Language('be', '白俄罗斯语', 'Беларуская', audio: false),
  Language('lv', '拉脱维亚语', 'Latviešu', audio: false),
  Language('et', '爱沙尼亚语', 'Eesti', audio: false),
  Language('kk', '哈萨克语', 'Қазақ тілі', audio: false),
  Language('ky', '柯尔克孜语', 'Кыргызча', audio: false),
  Language('tg', '塔吉克语', 'Тоҷикӣ', audio: false),
  Language('az', '阿塞拜疆语', 'Azərbaycan', audio: false),
  Language('jv', '爪哇语', 'Basa Jawa', audio: false),
  Language('ceb', '宿务语', 'Cebuano', audio: false),
  Language('gu', '古吉拉特语', 'ગુજરાતી', audio: false),
  Language('kn', '卡纳达语', 'ಕನ್ನಡ', audio: false),
  Language('ml', '马拉雅拉姆语', 'മലയാളം', audio: false),
  Language('mr', '马拉地语', 'मराठी', audio: false),
  Language('pa', '旁遮普语', 'ਪੰਜਾਬੀ', audio: false),
  Language('sw', '斯瓦希里语', 'Kiswahili', audio: false),
  Language('af', '南非荷兰语', 'Afrikaans', audio: false),
  Language('ca', '加泰罗尼亚语', 'Català', audio: false),
  Language('gl', '加利西亚语', 'Galego', audio: false),
  Language('ast', '阿斯图里亚斯语', 'Asturianu', audio: false),
];

Language languageByCode(String code, {String fallback = 'zh'}) {
  for (final l in allLanguages) {
    if (l.code == code) return l;
  }
  return allLanguages.firstWhere((l) => l.code == fallback);
}
