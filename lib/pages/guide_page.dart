import 'package:flutter/material.dart';

/// 使用说明
class GuidePage extends StatelessWidget {
  const GuidePage({super.key});

  static const _sections = <(String, String)>[
    (
      '这个 App 怎么收费？',
      'App 本身完全免费。翻译是由各家大模型公司（阿里、DeepSeek、智谱等）的 AI 完成的，'
          '你需要自己去他们官网注册、拿到一个“API Key”填进来。之后用多少，服务商就从你的账户里扣多少钱，'
          '钱直接付给服务商，跟本 App 无关。'
    ),
    (
      '什么是 API Key？',
      'API Key 就像一把“钥匙”，是一串以 sk- 等开头的字符。App 用它代表你去调用大模型。\n'
          '⚠️ 谁拿到你的 Key 就能花你的钱：不要发给别人、不要截图发群。'
          '如果不小心泄露了，到服务商后台删掉它、重新建一个即可。\n'
          '本 App 只把 Key 保存在你自己的手机上，不会上传到任何其他地方。'
    ),
    (
      '什么是 Token？',
      'Token 是大模型的计费单位，可以理解为“字数”。大约 1 个汉字 ≈ 1 个 Token，'
          '1 个英文单词 ≈ 1~2 个 Token。价格一般写成“X 元 / 百万 Token”。\n'
          '例：某模型输入 1 元、输出 4 元每百万 Token，翻译 1 万字大约花 0.07 元。'
          '语音按秒计算：同传模型每秒说话约 7 Token，每秒朗读约 12.5 Token。'
    ),
    (
      '三个功能分别用什么？',
      '🎙 同传对话：实时语音翻译，目前只有“阿里云百炼”支持，需填阿里云百炼的 Key（在“同传设置”里）。\n'
          '⌨️ 打字翻译：任何一家都可以，在“模型与 API Key”里选。\n'
          '📷 拍照翻译：需要能“看图”的模型（列表里标了“可看图”）。\n'
          '三个功能可以用不同的服务商，比如：同传用阿里云，打字和拍照用免费的智谱。'
    ),
    (
      '新手推荐怎么配？',
      '① 想零成本：注册智谱 AI（open.bigmodel.cn），打字用 glm-4.7-flash、拍照用 glm-4.6v-flash，都免费。\n'
          '② 想用语音同传：注册阿里云百炼，新用户有免费额度，一个 Key 三个功能都能用。\n'
          '③ 想要质量最好：DeepSeek Flash 性价比很高；海外用户可选 Claude / GPT / Gemini（需海外网络）。'
    ),
    (
      '怎么省钱？',
      '• 同传时不需要听翻译声音，就点右上角喇叭“关闭朗读”，只出文字，费用能降一半以上。\n'
          '• 同传 60 秒没人说话会自动暂停；不用时请点“停止”。\n'
          '• DeepSeek 在夜间和周末半价。\n'
          '• 去各家后台设置“余额提醒”，避免超支。'
    ),
    (
      '翻译不准怎么办？',
      '• 同传：在“同传设置 → 专有词表”里写上人名、地名、行业词的固定译法。\n'
          '• 说话时离手机近一点、一句一停顿，识别会更准。\n'
          '• 打字/拍照：换一个更强的模型（如 Qwen Plus、DeepSeek V4 Pro、GLM-5）。'
    ),
    (
      '常见报错',
      '• 401 / Key 无效：Key 没复制完整，或已被删除。\n'
          '• 402 / 余额不足：到服务商后台充值。\n'
          '• 404 / 模型不存在：模型名写错，或该模型已下线，换列表里的其他模型。\n'
          '• 网络连接失败：Gemini / OpenAI / Claude 需要海外网络。\n'
          '每家服务商设置页都有“测试连接”按钮，填好后先测一下。'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('使用说明')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final (title, body) in _sections)
            Card(
              child: ExpansionTile(
                initiallyExpanded: title == _sections.first.$1,
                title: Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(body,
                      style: TextStyle(height: 1.6, color: scheme.onSurface)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
