import 'package:flutter/material.dart';

import '../services/providers.dart';
import '../services/settings.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'guide_page.dart';
import 'language_page.dart';
import 'pricing_page.dart';
import 'providers_page.dart';
import 'settings_page.dart';

const appVersion = '1.2.2';

class MePage extends StatefulWidget {
  const MePage({super.key});

  @override
  State<MePage> createState() => _MePageState();
}

class _MePageState extends State<MePage> {
  final _s = AppSettings.instance;

  @override
  void initState() {
    super.initState();
    _s.addListener(_onSettings);
  }

  @override
  void dispose() {
    _s.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  void _go(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Widget _tile({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      leading: TileIcon(icon, color),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle,
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
      trailing: trailing ??
          Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final configured =
        providerDefs.where((p) => _s.isConfigured(p.id)).length;
    final topPad = MediaQuery.of(context).padding.top;

    return Scaffold(
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          // ---- 渐变头部 ----
          Container(
            padding: EdgeInsets.fromLTRB(20, topPad + 24, 20, 28),
            decoration: const BoxDecoration(
              gradient: AppColors.mineGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Image.asset('assets/app_icon.png'),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('同传翻译',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800)),
                          SizedBox(height: 2),
                          Text('60 种语言 · 语音 / 打字 / 拍照',
                              style: TextStyle(
                                  color: Colors.white70, fontSize: 13)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _Stat(
                        value: '$configured',
                        label: '已接入模型',
                        onTap: () => _go(const ProvidersPage())),
                    _Stat(
                        value: '${_s.myLang.nameZh}⇄${_s.otherLang.nameZh}',
                        label: '同传语言',
                        onTap: () => _go(LanguagePage(settings: _s))),
                    _Stat(
                        value: _s.speakAloud ? '开' : '关',
                        label: '语音播报',
                        onTap: () => _go(SettingsPage(settings: _s))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // ---- 免费说明 ----
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.other.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.verified_user_rounded,
                      color: AppColors.other, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '本 App 完全免费，不收集任何数据。翻译由你自己接入的大模型完成，'
                      '费用由服务商按用量直接收取，API Key 只保存在你的手机上。',
                      style: TextStyle(
                          color: scheme.onSurface, fontSize: 13, height: 1.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SectionCard(
            title: '模型',
            children: [
              _tile(
                icon: Icons.key_rounded,
                color: AppColors.brand,
                title: '模型与 API Key',
                subtitle: configured == 0
                    ? '还没有配置，点这里添加'
                    : '已配置 $configured 家服务商',
                trailing: configured == 0
                    ? const Pill('去设置', Colors.red)
                    : null,
                onTap: () => _go(const ProvidersPage()),
              ),
              _tile(
                icon: Icons.savings_rounded,
                color: Colors.orange,
                title: '费用对比',
                subtitle: '哪家最便宜、哪家免费',
                onTap: () => _go(const PricingPage()),
              ),
            ],
          ),
          SectionCard(
            title: '同传对话',
            children: [
              _tile(
                icon: Icons.translate_rounded,
                color: AppColors.other,
                title: '同传语言',
                subtitle:
                    '我说 ${_s.myLang.nameZh} ⇄ 对方说 ${_s.otherLang.nameZh}',
                onTap: () => _go(LanguagePage(settings: _s)),
              ),
              _tile(
                icon: Icons.graphic_eq_rounded,
                color: AppColors.brand2,
                title: '同传设置',
                subtitle: _s.apiKey.isEmpty
                    ? '未填写阿里云百炼 Key'
                    : '音色、专有词表、阿里云百炼 Key',
                onTap: () => _go(SettingsPage(settings: _s)),
              ),
            ],
          ),
          SectionCard(
            title: '帮助',
            children: [
              _tile(
                icon: Icons.menu_book_rounded,
                color: Colors.green,
                title: '使用说明',
                subtitle: '什么是 API Key / Token，怎么获取',
                onTap: () => _go(const GuidePage()),
              ),
            ],
          ),
          Center(
            child: Text('版本 $appVersion',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, required this.onTap});
  final String value;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Material(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                child: Column(
                  children: [
                    Text(value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(label,
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
