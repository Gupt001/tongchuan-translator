import 'languages.dart';

/// 对话中的一句话：原文 + 译文。
class Utterance {
  Utterance({required this.id, required this.from, required this.to});

  final String id;

  /// 说话人使用的语言
  final Language from;

  /// 译文语言
  final Language to;

  String source = '';
  bool sourceDone = false;

  String translation = '';
  bool translationDone = false;
}
