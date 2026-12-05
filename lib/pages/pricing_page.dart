import 'package:flutter/material.dart';

import '../services/providers.dart';

/// 费用对比：按“翻译 1 万字”估算各家各模型的费用并排序。
class PricingPage extends StatelessWidget {
  const PricingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final rows = <(ProviderDef, ModelOption)>[
      for (final p in providerDefs)
        for (final m in p.models) (p, m),
    ];
    final priced = rows.where((r) => r.$2.costPer10kChars != null).toList()
      ..sort((a, b) =>
          a.$2.costPer10kChars!.compareTo(b.$2.costPer10kChars!));
    final unpriced = rows.where((r) => r.$2.costPer10kChars == null).toList();

    String money(double v) => v == 0
        ? '免费'
        : v < 0.01
            ? '< 0.01 元'
            : '${v.toStringAsFixed(v < 1 ? 3 : 2)} 元';

    Widget row((ProviderDef, ModelOption) r, int rank) {
      final (p, m) = r;
      final cost = m.costPer10kChars;
      return ListTile(
        dense: true,
        leading: CircleAvatar(
          radius: 14,
          backgroundColor:
              rank < 3 ? Colors.green.withValues(alpha: 0.15) : scheme.surfaceContainerHighest,
          child: Text('${rank + 1}', style: const TextStyle(fontSize: 12)),
        ),
        title: Text(m.label),
        subtitle: Text(
          '${p.name}${p.overseas ? ' · 需海外网络' : ''}'
          '${m.vision ? ' · 可看图' : ''}'
          '${m.free || m.priceIn == null ? '' : '\n输入 ${m.priceIn!.toStringAsFixed(2)} / 输出 ${m.priceOut!.toStringAsFixed(2)} 元每百万Token'}'
          '${m.note.isEmpty ? '' : ' · ${m.note}'}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Text(
          cost == null ? '见官网' : money(cost),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: cost == 0 ? Colors.green.shade700 : scheme.onSurface,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('费用对比')),
      body: ListView(
        children: [
          Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              '💡 推荐\n'
              '• 零成本：智谱 GLM-4.7-Flash（打字）+ GLM-4.6V-Flash（拍照），完全免费\n'
              '• 最便宜付费：阿里 Qwen Flash、豆包 Seed 2.0 Mini，翻译 1 万字约 2~3 分钱\n'
              '• 质量优先：DeepSeek Flash、Qwen Plus、GLM-5\n'
              '• 语音同传：只有阿里云百炼支持，按语音时长计费（说话约 7 Token/秒，朗读约 12.5 Token/秒），'
              '关闭朗读可省一半以上，具体单价以百炼控制台账单为准',
              style: TextStyle(color: scheme.onPrimaryContainer, height: 1.6),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              '下表按“翻译 1 万个汉字”估算（约 1.1 万输入 + 1.5 万输出 Token），从便宜到贵排序。',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
          ),
          for (var i = 0; i < priced.length; i++) row(priced[i], i),
          if (unpriced.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Text('价格未公开或需在官网查看',
                  style: TextStyle(fontSize: 13, color: scheme.primary)),
            ),
            for (var i = 0; i < unpriced.length; i++)
              row(unpriced[i], priced.length + i),
          ],
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              '价格来自各家官网（查询日期 $pricingDate），美元按 1:$usdToCny 折算，'
              'DeepSeek 为工作日高峰价（夜间/周末半价）。价格可能调整，以官网为准。',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
