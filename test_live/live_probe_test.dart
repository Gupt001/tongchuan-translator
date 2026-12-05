// 临时联网测试：用 App 自己的 LiveTranslator 跑一遍真实的实时同传。
// 不在 test/ 目录下，平时的 flutter test 不会运行它。
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:zh_th_translator/languages.dart';
import 'package:zh_th_translator/services/live_translator.dart';
import 'package:zh_th_translator/services/settings.dart';

Uint8List pcmFromWav(Uint8List wav) {
  final bd = ByteData.sublistView(wav);
  var off = 12;
  while (off + 8 <= wav.length) {
    final id = String.fromCharCodes(wav.sublist(off, off + 4));
    final size = bd.getUint32(off + 4, Endian.little);
    if (id == 'data') return wav.sublist(off + 8, off + 8 + size);
    off += 8 + size + (size.isOdd ? 1 : 0);
  }
  throw 'no data chunk';
}

Uint8List wavFromPcm(Uint8List pcm, int rate) {
  final h = ByteData(44);
  void tag(int o, String s) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  const le = Endian.little;
  tag(0, 'RIFF');
  h.setUint32(4, 36 + pcm.length, le);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h.setUint32(16, 16, le);
  h.setUint16(20, 1, le);
  h.setUint16(22, 1, le);
  h.setUint32(24, rate, le);
  h.setUint32(28, rate * 2, le);
  h.setUint16(32, 2, le);
  h.setUint16(34, 16, le);
  tag(36, 'data');
  h.setUint32(40, pcm.length, le);
  return Uint8List.fromList([...h.buffer.asUint8List(), ...pcm]);
}

/// 24k → 16k 线性插值重采样
Uint8List resample(Uint8List pcm, int from, int to) {
  final src = Int16List.sublistView(pcm, 0, pcm.length - pcm.length % 2);
  final n = (src.length * to / from).floor();
  final out = Int16List(n);
  for (var i = 0; i < n; i++) {
    final pos = i * from / to;
    final j = pos.floor();
    final f = pos - j;
    final a = src[j.clamp(0, src.length - 1)];
    final b = src[(j + 1).clamp(0, src.length - 1)];
    out[i] = (a + (b - a) * f).round();
  }
  return out.buffer.asUint8List();
}

void main() {
  test('live translate', () async {
    final env = Platform.environment;
    final dir = env['LIVE_DIR']!;
    final from = languageByCode(env['LIVE_FROM'] ?? 'zh');
    final to = languageByCode(env['LIVE_TO'] ?? 'th');
    // 输入文件前缀：中文用电脑合成的 zhN.wav，其他语言用上一轮译文语音 {code}_inN.wav
    final prefix = env['LIVE_IN'] ?? (from.code == 'zh' ? 'zh' : '${from.code}_in');
    final key = File('$dir/key.txt').readAsStringSync().trim();
    final settings = AppSettings(
        apiKey: key,
        wsUrl: env['LIVE_URL'] ?? AppSettings.defaultWsUrl,
        voice: env['LIVE_VOICE'] ?? '',
        myLangCode: from.code,
        otherLangCode: to.code)
      ..glossary = env['LIVE_GLOSSARY'] ?? '';

    final log = StringBuffer();
    final audio = BytesBuilder();
    final clips = <Uint8List>[];
    final t = LiveTranslator(settings);
    t.events.listen((e) {
      switch (e) {
        case SourceUpdate ev:
          if (ev.done) log.writeln('原文[${ev.itemId}]: ${ev.text}');
        case TranslationUpdate ev:
          if (ev.done) log.writeln('译文[${ev.sourceItemId}]: ${ev.text}');
        case AudioChunk ev:
          audio.add(ev.pcm);
        case AudioDone _:
          clips.add(audio.takeBytes());
        case LiveError ev:
          log.writeln('错误: ${ev.message}');
        case LiveClosed _:
          log.writeln('连接关闭');
      }
    });

    final sw = Stopwatch()..start();
    try {
      await t.start(from: from, to: to);
    } catch (e) {
      File('$dir/result_${from.code}.txt').writeAsStringSync('启动失败: $e\n');
      rethrow;
    }
    log.writeln('连接成功，用时 ${sw.elapsedMilliseconds}ms');

    final silence = Uint8List(3200); // 100ms
    final files = Directory(dir)
        .listSync()
        .whereType<File>()
        .where((f) => RegExp('[\\\\/]$prefix\\d+\\.wav\$').hasMatch(f.path))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      final pcm = pcmFromWav(f.readAsBytesSync());
      for (var i = 0; i < pcm.length; i += 3200) {
        t.appendAudio(pcm.sublist(i, (i + 3200).clamp(0, pcm.length)));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      for (var i = 0; i < 20; i++) {
        t.appendAudio(silence);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    for (var i = 0; i < 30; i++) {
      t.appendAudio(silence);
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await t.stop();
    if (audio.length > 0) clips.add(audio.takeBytes());
    await Future<void>.delayed(const Duration(milliseconds: 300));

    for (var i = 0; i < clips.length; i++) {
      File('$dir/out_${from.code}_$i.wav').writeAsBytesSync(
          wavFromPcm(clips[i], LiveTranslator.outputSampleRate));
      {
        File('$dir/${to.code}_in$i.wav').writeAsBytesSync(wavFromPcm(
            resample(clips[i], LiveTranslator.outputSampleRate, 16000),
            16000));
      }
      log.writeln('语音片段 $i: ${(clips[i].length / 2 / LiveTranslator.outputSampleRate).toStringAsFixed(2)} 秒');
    }
    File('$dir/result_${from.code}.txt')
        .writeAsStringSync(log.toString(), encoding: utf8);
    await t.dispose();
  }, timeout: const Timeout(Duration(minutes: 3)));
}
