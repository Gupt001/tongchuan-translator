import 'package:flutter/material.dart';

import 'conversation_page.dart';
import 'me_page.dart';
import 'photo_page.dart';
import 'text_page.dart';

/// 首页框架：底部四个功能页签
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0, this.debugPages});

  /// 仅用于截图 / 宣传素材：初始页签与替换的页面
  final int initialIndex;
  final List<Widget>? debugPages;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _index = widget.initialIndex;

  static const _pages = <Widget>[
    ConversationPage(),
    TextPage(),
    PhotoPage(),
    MePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: widget.debugPages ?? _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.record_voice_over_outlined),
              selectedIcon: Icon(Icons.record_voice_over),
              label: '同传对话'),
          NavigationDestination(
              icon: Icon(Icons.keyboard_outlined),
              selectedIcon: Icon(Icons.keyboard),
              label: '打字翻译'),
          NavigationDestination(
              icon: Icon(Icons.photo_camera_outlined),
              selectedIcon: Icon(Icons.photo_camera),
              label: '拍照翻译'),
          NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: '我的'),
        ],
      ),
    );
  }
}
