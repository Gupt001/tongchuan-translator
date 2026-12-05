<p align="center">
  <img src="assets/app_icon.png" width="120" alt="同传翻译图标">
</p>

<h1 align="center">同传翻译</h1>

<p align="center">
  开口即译，沟通无界 · 免费开源的多语言翻译 App<br>
  实时语音同传 | 打字翻译 | 拍照翻译 · 60 种语言
</p>

<p align="center">
  <a href="../../releases/latest"><b>⬇️ 下载安卓安装包（APK）</b></a>
</p>

---

## 这是什么

一个**公益、免费、无广告**的翻译 App，最初为中文 ⇄ 泰语交流而做，现已支持 60 种语言。

- **不收费、不收集任何数据**：App 本身不连接作者的任何服务器。
- **自己接入大模型**：在 App 里填入你自己的大模型 API Key（阿里云百炼、DeepSeek、智谱等），翻译费用由服务商按用量直接收取；智谱等服务商有**完全免费**的模型可用。
- **Key 只保存在你的手机上**。

| 同传对话 | 打字翻译 | 拍照翻译 |
|:---:|:---:|:---:|
| <img src="test_promo/frames/conv_full.png" width="240"> | <img src="test_promo/frames/text_result.png" width="240"> | <img src="test_promo/frames/photo_result.png" width="240"> |

## 功能

| 页签 | 功能 |
|---|---|
| 🎙 同传对话 | 面对面实时语音互译：双方各一个按钮，说完停顿一下自动翻译并朗读；60 种语言（29 种可朗读）；专有词表；可关闭朗读省钱；60 秒无人说话自动暂停 |
| ⌨️ 打字翻译 | 任选服务商 / 模型；自动识别源语言；朗读、复制、翻译记录 |
| 📷 拍照翻译 | 拍照或从相册选图，识别图中文字并翻译（菜单、路牌、说明书等） |
| 👤 我的 | 模型与 API Key 管理（含获取步骤、测试连接）、费用对比、使用说明 |

**支持的服务商**：阿里云百炼、DeepSeek、智谱 GLM、火山方舟（豆包）、硅基流动、Kimi、Gemini、OpenAI、Claude，以及任何 OpenAI 兼容接口。
实时语音同传目前只有阿里云百炼（`qwen3.5-livetranslate-flash-realtime`）支持。

> App 内的模型价格为整理时的参考价，实际以各服务商官网为准。

## 安装

1. 到 [Releases](../../releases/latest) 下载最新的 `同传翻译-vX.X.X.apk`，在安卓手机上打开安装。
2. 手机提示“允许安装未知来源应用”时选择允许；部分手机提示“未经检测”是因为没有上架应用商店，选择继续安装即可。
3. 打开 App →「我的」→「模型与 API Key」，按页面里的步骤获取并填入 Key。不知道选哪家，看「我的」→「费用对比」。

## 从源码编译

需要 [Flutter](https://flutter.dev) 3.x 和 Android SDK。

```bash
flutter pub get
flutter build apk --release
```

- 没有 `android/key.properties` 时会自动使用调试签名，可以正常编译和安装。
- Flutter 的编译器不支持中文路径，项目请放在纯英文路径下。
- `android/` 里默认使用阿里云 Maven 镜像（国内更快），并保留了官方源作为后备。
- iOS 需要在 Mac 上用 Xcode 编译，尚未在 iOS 真机测试。

### 测试

```bash
flutter test test                              # 单元测试
flutter test test_shots --update-goldens       # 生成界面截图到 test_shots/shots/
flutter test test_promo --update-goldens       # 生成宣传素材画面到 test_promo/frames/
```

`test_live/live_probe_test.dart` 会用真实 API 测一遍语音翻译，需要你自己的 Key（见文件内说明），默认不运行。

## 代码结构

| 文件 | 作用 |
|---|---|
| `lib/pages/home_shell.dart` | 底部四个页签 |
| `lib/pages/conversation_page.dart` | 同传对话 |
| `lib/pages/text_page.dart` / `photo_page.dart` | 打字翻译 / 拍照翻译 |
| `lib/pages/providers_page.dart` | 服务商列表与单个服务商设置 |
| `lib/pages/pricing_page.dart` / `guide_page.dart` | 费用对比 / 使用说明 |
| `lib/services/providers.dart` | **服务商、模型、价格数据**（价格变动时改这里） |
| `lib/services/llm_client.dart` | 通用 OpenAI 兼容客户端（文字、看图） |
| `lib/services/live_translator.dart` | 阿里云实时同传 WebSocket 协议 |
| `lib/services/settings.dart` | 所有设置的保存读取 |
| `lib/languages.dart` | 60 种语言表 |
| `promo/` | 宣传片生成脚本（Python + ffmpeg） |

## 计划中

- 同传“省钱模式”：语音识别 + 任意文字大模型 + 手机朗读
- 面对面分屏（上半屏倒转给对面的人看）
- 对讲机模式：一个按钮自动识别两种语言

欢迎提 Issue 和 Pull Request。

## 许可证

[MIT](LICENSE)，可以自由使用、修改和分发。
