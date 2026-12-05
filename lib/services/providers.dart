/// 支持的大模型服务商（全部通过 OpenAI 兼容的 /chat/completions 接口调用）。
///
/// 价格数据来自各家官网（2026-12-04 查询），单位：元 / 百万 Token。
/// 美元价格按 1 美元 ≈ 7.2 元折算。价格会变动，以官网为准。
library;

const usdToCny = 7.2;
const pricingDate = '2026-12-04';

class ModelOption {
  const ModelOption(
    this.id,
    this.label, {
    this.priceIn,
    this.priceOut,
    this.free = false,
    this.vision = false,
    this.note = '',
  });

  /// 填到接口 model 字段的字符串
  final String id;
  final String label;

  /// 输入 / 输出价格（元 / 百万 Token），null 表示官网未查到
  final double? priceIn;
  final double? priceOut;
  final bool free;

  /// 能否看图（拍照翻译需要）
  final bool vision;
  final String note;

  /// 估算：翻译 1 万个汉字（约 1.1 万输入 Token + 1.5 万输出 Token）的费用
  double? get costPer10kChars {
    if (free) return 0;
    if (priceIn == null || priceOut == null) return null;
    return (11000 * priceIn! + 15000 * priceOut!) / 1e6;
  }
}

class ProviderDef {
  const ProviderDef({
    required this.id,
    required this.name,
    required this.baseUrl,
    required this.keyUrl,
    required this.steps,
    required this.models,
    required this.defaultText,
    this.defaultVision,
    this.overseas = false,
    this.realtimeVoice = false,
    this.omitTemperature = false,
    this.extraBody = const {},
    this.summary = '',
    this.freeQuota = '',
  });

  final String id;
  final String name;
  final String baseUrl;
  final String keyUrl;

  /// 获取 API Key 的步骤
  final List<String> steps;
  final List<ModelOption> models;
  final String defaultText;
  final String? defaultVision;

  /// 需要海外网络才能访问
  final bool overseas;

  /// 支持实时语音同传（目前只有阿里云百炼）
  final bool realtimeVoice;

  /// 该接口不接受 temperature 参数
  final bool omitTemperature;

  /// 每次请求额外附带的参数（例如关闭“深度思考”，翻译更快更省）
  final Map<String, dynamic> extraBody;

  final String summary;
  final String freeQuota;

  bool get supportsVision => models.any((m) => m.vision);

  ModelOption? model(String id) {
    for (final m in models) {
      if (m.id == id) return m;
    }
    return null;
  }
}

double _usd(double v) => v * usdToCny;

final List<ProviderDef> providerDefs = [
  ProviderDef(
    id: 'aliyun',
    name: '阿里云百炼（通义千问）',
    baseUrl: 'https://dashscope.aliyuncs.com/compatible-mode/v1',
    keyUrl: 'https://bailian.console.aliyun.com/',
    realtimeVoice: true,
    summary: '唯一支持“实时语音同传”的服务商；文字、拍照翻译也都能用。',
    freeQuota: '新用户部分模型各送 100 万 Token（北京地域，90 天内有效）',
    steps: const [
      '打开 bailian.console.aliyun.com，用阿里云账号登录（没有就注册并实名认证）',
      '首次进入按提示“开通服务”（免费）',
      '左侧菜单或右上角头像里找到“API Key”，点“创建 API Key”，地域选“华北2（北京）”',
      '复制 sk- 开头的密钥（只显示一次），粘贴到本 App',
    ],
    extraBody: const {'enable_thinking': false},
    defaultText: 'qwen-flash',
    defaultVision: 'qwen3-vl-plus',
    models: const [
      ModelOption('qwen-flash', 'Qwen Flash（最便宜）', priceIn: 0.15, priceOut: 1.5),
      ModelOption('qwen3.8-flash', 'Qwen3.8 Flash（送100万Token，可看图）',
          priceIn: 0.8, priceOut: 2.7, vision: true),
      ModelOption('qwen-plus', 'Qwen Plus（均衡）', priceIn: 0.8, priceOut: 2),
      ModelOption('qwen4-max', 'Qwen4 Max（最强）', priceIn: 10, priceOut: 30),
      ModelOption('qwen3-vl-plus', 'Qwen3 VL Plus（看图专用）',
          priceIn: 1, priceOut: 10, vision: true),
    ],
  ),
  ProviderDef(
    id: 'deepseek',
    name: 'DeepSeek 深度求索',
    baseUrl: 'https://api.deepseek.com',
    keyUrl: 'https://platform.deepseek.com/api_keys',
    summary: '翻译质量好，价格低；夜间和周末半价。',
    freeQuota: '官网未写明赠送额度',
    steps: const [
      '打开 platform.deepseek.com，手机号注册登录',
      '先在“充值”里充值少量金额（如 10 元）',
      '左侧点“API keys” →“创建 API key”',
      '复制 sk- 开头的密钥（只显示一次），粘贴到本 App',
    ],
    defaultText: 'deepseek-flash',
    defaultVision: 'deepseek-flash',
    models: const [
      ModelOption('deepseek-flash', 'DeepSeek Flash（推荐，可看图）',
          priceIn: 2, priceOut: 8, vision: true, note: '高峰价；夜间/周末半价'),
      ModelOption('deepseek-v4-pro', 'DeepSeek V4 Pro（更强，不能看图）',
          priceIn: 9, priceOut: 27, note: '高峰价；夜间/周末半价'),
    ],
  ),
  ProviderDef(
    id: 'zhipu',
    name: '智谱 AI（GLM）',
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    keyUrl: 'https://bigmodel.cn/usercenter/proj-mgmt/apikeys',
    summary: '有完全免费的文字模型和看图模型，零成本首选。',
    freeQuota: 'GLM-4.7-Flash、GLM-4.6V-Flash 永久免费',
    steps: const [
      '打开 open.bigmodel.cn，右上角注册/登录',
      '进入“个人中心”→“API Keys”',
      '点“添加新的 API Key”并复制（用“标准模型 API”的 Key）',
      '粘贴到本 App',
    ],
    extraBody: const {
      'thinking': {'type': 'disabled'}
    },
    defaultText: 'glm-4.7-flash',
    defaultVision: 'glm-4.6v-flash',
    models: const [
      ModelOption('glm-4.7-flash', 'GLM-4.7 Flash（免费）', free: true),
      ModelOption('glm-4.6v-flash', 'GLM-4.6V Flash（免费，看图）',
          free: true, vision: true),
      ModelOption('glm-5.3-flash', 'GLM-5.3 Flash（便宜，可看图）',
          priceIn: 0.8, priceOut: 2.8, vision: true),
      ModelOption('glm-5', 'GLM-5', priceIn: 4, priceOut: 18),
      ModelOption('glm-5.2', 'GLM-5.2（最强）', priceIn: 8, priceOut: 28),
    ],
  ),
  ProviderDef(
    id: 'doubao',
    name: '火山方舟（字节豆包）',
    baseUrl: 'https://ark.cn-beijing.volces.com/api/v3',
    keyUrl: 'https://console.volcengine.com/ark/region:ark+cn-beijing/apiKey',
    summary: '价格很低；模型名如报错，请到方舟控制台复制准确的模型 ID。',
    freeQuota: '官网未写明赠送额度',
    steps: const [
      '打开 console.volcengine.com/ark，注册登录火山引擎并实名',
      '左侧“API Key 管理”→“创建 API Key”',
      '在“开通管理”里开通要用的豆包模型',
      '复制 API Key 粘贴到本 App',
    ],
    defaultText: 'doubao-seed-2.0-mini',
    defaultVision: 'doubao-seed-2.1-lite',
    models: const [
      ModelOption('doubao-seed-2.0-mini', '豆包 Seed 2.0 Mini（最便宜）',
          priceIn: 0.2, priceOut: 2.0),
      ModelOption('doubao-seed-2.0-lite', '豆包 Seed 2.0 Lite',
          priceIn: 0.6, priceOut: 3.6),
      ModelOption('doubao-seed-2.1-lite', '豆包 Seed 2.1 Lite（可看图*）',
          priceIn: 0.8, priceOut: 2.7, vision: true, note: '看图能力以控制台为准'),
      ModelOption('doubao-seed-2.1-pro', '豆包 Seed 2.1 Pro（最强）',
          priceIn: 6, priceOut: 30),
    ],
  ),
  ProviderDef(
    id: 'siliconflow',
    name: '硅基流动 SiliconFlow',
    baseUrl: 'https://api.siliconflow.cn/v1',
    keyUrl: 'https://cloud.siliconflow.cn/account/ak',
    summary: '聚合多家开源模型，有免费的腾讯混元翻译模型。',
    freeQuota: '部分模型免费（如 Hunyuan-MT-7B）',
    steps: const [
      '打开 cloud.siliconflow.cn，手机号或邮箱登录',
      '左侧“API 密钥”→“新建 API 密钥”',
      '复制密钥粘贴到本 App',
    ],
    defaultText: 'tencent/Hunyuan-MT-7B',
    defaultVision: 'Qwen/Qwen2.5-VL-72B-Instruct',
    models: const [
      ModelOption('tencent/Hunyuan-MT-7B', '腾讯混元翻译 MT-7B（免费）', free: true),
      ModelOption('Qwen/Qwen3.5-9B', 'Qwen3.5 9B', priceIn: 0.5, priceOut: 4),
      ModelOption('deepseek-ai/DeepSeek-V3.2', 'DeepSeek V3.2',
          priceIn: 4, priceOut: 6),
      ModelOption('Qwen/Qwen2.5-VL-72B-Instruct', 'Qwen2.5 VL 72B（看图）',
          vision: true, note: '价格见官网'),
    ],
  ),
  ProviderDef(
    id: 'kimi',
    name: '月之暗面 Kimi',
    baseUrl: 'https://api.moonshot.cn/v1',
    keyUrl: 'https://platform.kimi.com/console/api-keys',
    summary: '长文本能力强；新用户认证送 15 元代金券。',
    freeQuota: '新用户实名认证送 15 元代金券（需先充值 10 元解锁）',
    steps: const [
      '打开 platform.kimi.com，注册登录并完成认证',
      '进入“API Key 管理”→“新建”',
      '复制密钥粘贴到本 App',
    ],
    defaultText: 'kimi-k3.1-pro',
    defaultVision: 'kimi-k3.1-pro',
    models: const [
      ModelOption('kimi-k3.1-pro', 'Kimi K3.1 Pro（可看图）',
          vision: true, note: '价格见官网'),
      ModelOption('kimi-k3', 'Kimi K3（可看图）', vision: true, note: '价格见官网'),
    ],
  ),
  ProviderDef(
    id: 'gemini',
    name: 'Google Gemini',
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    keyUrl: 'https://aistudio.google.com/apikey',
    overseas: true,
    summary: '有免费额度（免费档的数据会被谷歌用于改进产品）；需海外网络。',
    freeQuota: 'Flash-Lite 等模型有免费档',
    steps: const [
      '（需海外网络）打开 aistudio.google.com/apikey，用谷歌账号登录',
      '点“Create API key”',
      '复制密钥粘贴到本 App',
    ],
    defaultText: 'gemini-3.5-flash-lite',
    defaultVision: 'gemini-3.5-flash-lite',
    models: [
      ModelOption('gemini-3.5-flash-lite', 'Gemini 3.5 Flash-Lite（有免费档，可看图）',
          priceIn: _usd(0.30), priceOut: _usd(2.50), vision: true),
      ModelOption('gemini-4-hydrogen', 'Gemini 4 Hydrogen（可看图）',
          priceIn: _usd(1.5), priceOut: _usd(7.5), vision: true),
      ModelOption('gemini-4-neon', 'Gemini 4 Neon（强）',
          priceIn: _usd(3), priceOut: _usd(15), vision: true),
    ],
  ),
  ProviderDef(
    id: 'openai',
    name: 'OpenAI（ChatGPT）',
    baseUrl: 'https://api.openai.com/v1',
    keyUrl: 'https://platform.openai.com/api-keys',
    overseas: true,
    summary: '需海外网络和海外支付方式。',
    freeQuota: '无免费额度',
    steps: const [
      '（需海外网络）打开 platform.openai.com 登录',
      '在 Billing 里充值',
      '打开 API keys →“Create new secret key”',
      '复制密钥粘贴到本 App',
    ],
    defaultText: 'gpt-6-luna',
    defaultVision: 'gpt-6-luna',
    models: [
      ModelOption('gpt-6-luna', 'GPT-6 Luna（便宜，可看图）',
          priceIn: _usd(0.10), priceOut: _usd(0.50), vision: true),
      ModelOption('gpt-6.2-sol', 'GPT-6.2 Sol（强，可看图）',
          priceIn: _usd(2), priceOut: _usd(10), vision: true),
    ],
  ),
  ProviderDef(
    id: 'claude',
    name: 'Anthropic Claude',
    baseUrl: 'https://api.anthropic.com/v1',
    keyUrl: 'https://platform.claude.com/keys/api-keys',
    overseas: true,
    omitTemperature: true,
    summary: '翻译自然流畅；需海外网络和海外支付方式。',
    freeQuota: '无免费额度（最低充值 5 美元）',
    steps: const [
      '（需海外网络）打开 platform.claude.com 登录',
      '在 Billing 里充值',
      '打开 API Keys →“Create Key”',
      '复制密钥粘贴到本 App',
    ],
    defaultText: 'claude-haiku-5-5',
    defaultVision: 'claude-haiku-5-5',
    models: [
      ModelOption('claude-haiku-5-5', 'Claude Haiku 5.5（便宜，可看图）',
          priceIn: _usd(0.10), priceOut: _usd(0.50), vision: true),
      ModelOption('claude-sonnet-5-5', 'Claude Sonnet 5.5（强，可看图）',
          priceIn: _usd(2), priceOut: _usd(10), vision: true),
    ],
  ),
  const ProviderDef(
    id: 'custom',
    name: '自定义（OpenAI 兼容接口）',
    baseUrl: '',
    keyUrl: '',
    summary: '任何兼容 OpenAI 格式的服务（如中转站、本地部署），自己填地址和模型名。',
    steps: [
      '填写服务商提供的接口地址（一般以 /v1 结尾）',
      '填写 API Key 和模型名',
    ],
    defaultText: '',
    defaultVision: '',
    models: [],
  ),
];

ProviderDef providerById(String id) =>
    providerDefs.firstWhere((p) => p.id == id, orElse: () => providerDefs.first);
