import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../languages.dart';
import 'providers.dart';
import 'settings.dart';

class LlmException implements Exception {
  LlmException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 拍照翻译结果
class PhotoResult {
  PhotoResult(this.original, this.translation);
  final String original;
  final String translation;
}

/// 通用大模型客户端：所有服务商都走 OpenAI 兼容的 /chat/completions。
class LlmClient {
  LlmClient(this.settings, {http.Client? client})
      : _client = client ?? http.Client();

  final AppSettings settings;
  final http.Client _client;

  // ---------------- 翻译功能 ----------------

  /// 文字翻译。from 为 null 表示自动识别。
  Future<String> translateText({
    required String text,
    Language? from,
    required Language to,
  }) {
    final id = settings.textProviderId;
    final src = from == null
        ? 'Detect the source language automatically.'
        : 'The source language is ${from.nameZh} (${from.code}).';
    return chat(
      providerId: id,
      model: settings.textModelFor(id),
      messages: [
        {
          'role': 'system',
          'content': 'You are a professional translator. $src '
              'Translate the user\'s text into ${to.nameZh} (language code: ${to.code}). '
              'Preserve the meaning, tone, names, numbers and formatting (line breaks, lists). '
              'Use natural, idiomatic wording a native speaker would use. '
              'Output ONLY the translation, with no explanations, notes, quotes or romanization.',
        },
        {'role': 'user', 'content': text},
      ],
    );
  }

  /// 拍照翻译：识别图片中的文字并翻译
  Future<PhotoResult> translatePhoto({
    required Uint8List jpeg,
    required Language to,
  }) async {
    final id = settings.visionProviderId;
    final out = await chat(
      providerId: id,
      model: settings.visionModelFor(id),
      messages: [
        {
          'role': 'user',
          'content': [
            {
              'type': 'image_url',
              'image_url': {'url': 'data:image/jpeg;base64,${base64Encode(jpeg)}'},
            },
            {
              'type': 'text',
              'text': 'Read all the text in this image (signs, menus, labels, documents, screens). '
                  'Translate it into ${to.nameZh} (language code: ${to.code}) accurately and naturally, '
                  'keeping the original reading order and line structure. '
                  'Reply in exactly this format and nothing else:\n'
                  '### ORIGINAL\n<the original text as it appears>\n'
                  '### TRANSLATION\n<the translation>\n'
                  'If the image contains no text, write "(no text)" under ORIGINAL and briefly describe '
                  'the image in ${to.nameZh} under TRANSLATION.',
            },
          ],
        },
      ],
      timeout: const Duration(seconds: 90),
    );
    return parsePhotoReply(out);
  }

  static PhotoResult parsePhotoReply(String out) {
    final t = out.indexOf('### TRANSLATION');
    if (t < 0) return PhotoResult('', out.trim());
    var original = out.substring(0, t);
    final o = original.indexOf('### ORIGINAL');
    if (o >= 0) original = original.substring(o + '### ORIGINAL'.length);
    return PhotoResult(
      original.trim(),
      out.substring(t + '### TRANSLATION'.length).trim(),
    );
  }

  /// 测试 Key 和模型是否可用
  Future<String> test(String providerId, String model) => chat(
        providerId: providerId,
        model: model,
        messages: [
          {'role': 'user', 'content': 'Translate into Chinese, output only the translation: Hello, nice to meet you.'},
        ],
        timeout: const Duration(seconds: 30),
      );

  // ---------------- 通用调用 ----------------

  Future<String> chat({
    required String providerId,
    required String model,
    required List<Map<String, dynamic>> messages,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final def = providerById(providerId);
    final cfg = settings.config(providerId);
    final key = cfg.apiKey.trim();
    if (key.isEmpty) {
      throw LlmException('还没有填写「${def.name}」的 API Key，请到“我的 → 模型与 API Key”里设置');
    }
    var base = providerId == 'custom' ? cfg.baseUrl.trim() : def.baseUrl;
    if (base.isEmpty) throw LlmException('请先填写自定义接口地址');
    if (model.trim().isEmpty) throw LlmException('请先填写模型名');
    while (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/chat/completions')) {
      base = base.substring(0, base.length - '/chat/completions'.length);
    }

    final body = <String, dynamic>{
      'model': model.trim(),
      'messages': messages,
      'stream': false,
      if (!def.omitTemperature) 'temperature': 0.3,
      ...def.extraBody,
    };

    final http.Response resp;
    try {
      resp = await _client
          .post(
            Uri.parse('$base/chat/completions'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $key',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw LlmException('请求超时，请检查网络后重试'
          '${def.overseas ? '（${def.name} 需要海外网络）' : ''}');
    } on SocketException {
      throw LlmException('网络连接失败'
          '${def.overseas ? '（${def.name} 需要海外网络）' : '，请检查网络'}');
    } on http.ClientException catch (e) {
      throw LlmException('网络错误：${e.message}');
    } on FormatException {
      throw LlmException('接口地址格式不正确');
    }

    final text = utf8.decode(resp.bodyBytes);
    if (resp.statusCode != 200) {
      throw LlmException(_describeError(def, resp.statusCode, text));
    }
    try {
      final data = jsonDecode(text) as Map<String, dynamic>;
      final msg = (data['choices'] as List).first['message'];
      final content = msg['content'];
      String out;
      if (content is String) {
        out = content;
      } else if (content is List) {
        out = content
            .whereType<Map>()
            .map((p) => p['text'] ?? '')
            .join();
      } else {
        out = '';
      }
      // 去掉部分模型输出的“思考过程”
      out = out.replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '').trim();
      if (out.isEmpty) throw LlmException('模型返回了空结果，请重试或换个模型');
      return out;
    } on LlmException {
      rethrow;
    } catch (_) {
      throw LlmException('无法解析模型返回的内容');
    }
  }

  static String _describeError(ProviderDef def, int status, String body) {
    String? detail;
    try {
      final j = jsonDecode(body);
      final e = j is List ? j.first['error'] : j['error'];
      detail = (e is Map ? e['message'] : e)?.toString();
    } catch (_) {}
    final hint = switch (status) {
      400 => '请求参数有误（常见原因：模型名不对，或该模型不支持图片）',
      401 => 'API Key 无效，请检查是否复制完整',
      402 => '账户余额不足，请到${def.name}后台充值',
      403 => '没有权限（模型未开通，或 Key 无权限）',
      404 => '模型不存在或接口地址错误，请检查模型名',
      429 => '请求太频繁或额度用完，请稍后再试',
      >= 500 => '${def.name}服务暂时不可用，请稍后再试',
      _ => '请求失败',
    };
    if (detail != null && detail.length > 200) {
      detail = '${detail.substring(0, 200)}…';
    }
    return detail == null ? '$hint（$status）' : '$hint（$status）\n$detail';
  }
}
