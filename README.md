# 即時逐字稿（Live Transcribe）原型

聽現場講嘢 → 即時逐字稿 → 定時更新重點 → 停止後出會後總結，可以翻譯同匯出。
一個 App，兩個模式，喺「設定」入面用「AI 模式（AI Empower）」開關切換：

| 模式 | 轉文字 | 重點、總結、翻譯 | 要唔要 AI 帳戶 |
| --- | --- | --- | --- |
| 離線（預設） | 本機 Whisper（whisper.cpp） | 本機 Qwen2.5 3B（llama.cpp） | 唔使 |
| AI 模式 | 本機 Whisper，或 ChatGPT／Gemini 語音 | Claude、ChatGPT、Gemini、DeepSeek 任揀（亦可用本機） | 自己嘅 API key |

一套 Flutter 程式碼，出 Mac、Windows、iPhone、Android。

## 喺 MacBook 運行

1. 安裝 Xcode（App Store）同 Flutter（https://docs.flutter.dev/get-started/install/macos ），Flutter 要 3.44 或之後。
2. 喺 Terminal：

```bash
cd live_transcribe
flutter pub get

flutter run -d macos
```

3. 第一次開始錄音，macOS 會問可唔可以用咪高峰，揀「允許」。
4. 第一次會自動下載模型：Whisper small 約 500 MB；離線模式嘅本機 AI 模型約 2 GB。之後唔使再下載。


## 會議模式（建議，同外國人開會用）

1. 去 https://platform.openai.com/api-keys 開一個 OpenAI API key（建議喺 OpenAI 網站設每月上限）。
2. 打開 App →「設定」→ 最上面「會議模式」，貼上 API key，撳「一鍵設定會議模式」，再撳右上角「儲存」。
3. 撳開始錄音。對方每講完一句（停低大約半秒），一兩秒內就會出原文，右邊出繁體中文翻譯；你講中文就會譯做英文或者韓文（喺設定揀）。重點每 30 秒更新一次。

費用大約每錄一個鐘 US$0.5 至 1，只係錄緊先收錢。網上會議請用喇叭播聲，等電腦咪聽到對方。

## 出可以俾朋友安裝嘅版本

- Windows（要喺 Windows 電腦 build）：`flutter build windows --release`，然後將成個 `build/windows/x64/runner/Release` 資料夾壓縮俾朋友，佢解壓後撳 `live_transcribe.exe` 就開到。之後會整成安裝程式。
- Mac（要喺 Mac build）：`flutter build macos --release`，App 喺 `build/macos/Build/Products/Release/`。未簽名嘅 App，朋友第一次要右撳「打開」。想冇警告，要 Apple Developer 帳戶（每年 US$99）做簽名同公證。

需要 macOS 14 或之後，建議 Apple 晶片（M1 或之後）。

## AI 模式設定（AI Empower）

撳右上角「設定」，開「AI 模式（AI Empower）」，然後揀：

- **登入 OpenRouter（建議）**：撳「登入 OpenRouter」，喺瀏覽器登入用戶自己嘅 OpenRouter 帳戶，App 就會攞到一條屬於用戶嘅 key。一個帳戶用得 Claude、ChatGPT、Gemini、DeepSeek，費用喺用戶自己嘅 OpenRouter 餘額扣。
- **進階：直接填各家 API key**：每個都有「攞 key」掣帶你去申請。Gemini 有免費額度。要用 ChatGPT／Gemini「聽聲」就要喺度填 OpenAI 或 Gemini 嘅 key。
- key 只會存喺呢部機嘅安全儲存（Mac：Keychain；Windows：Credential Locker）。

注意：ChatGPT Plus、Claude Pro 呢類月費 plan，暫時唔可以俾一般第三方 App 用。OpenAI 嘅「Sign in with ChatGPT」只開放俾少數合作夥伴，之後如果開放再加。

## 其他平台（未測試）

```bash
flutter run -d windows        # 要喺 Windows 電腦上行
flutter run -d <iPhone 名>    # 要 Mac＋Xcode
flutter run -d <Android 裝置>
```

## 程式碼結構

```
lib/
  core/      設定（包括 AI 模式開關）、資料格式、儲存、匯出
  speech/    語音轉文字：本機 Whisper、雲端（OpenAI／Gemini）
  ai/        分析同翻譯：Claude、OpenAI、Gemini、DeepSeek、本機模型，加提示
  live/      錄音流程：錄音 → 轉文字 → 定時重點 → 總結 → 儲存
  ui/        畫面：紀錄列表、錄音中、紀錄詳情、設定
```

## 已知限制（原型）

- 未喺真機測試過，只通過咗 `flutter analyze`。第一次喺 Mac 行可能要修小問題。
- 逐字稿每 10 秒落一段，時間戳係大約。
- 雲端語音每 8 秒送一段，段與段之間可能切斷一兩個字。
- 未有講者辨識、未錄到電腦播出嚟嘅聲（例如 Zoom）。呢啲係第二期。
- 廣東話準確度要用真錄音測試，可以喺設定試 `medium` 模型或者雲端語音。
