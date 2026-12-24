# 圣诞小屋《今晚，挤一挤》配乐参考与 Lyria 提示词

为 Google Flow Music（Lyria 4）准备的三套参考路线，外加一版纯文字直出提示词。所有 `.wav` 音频受仓库 [.gitignore](../../.gitignore) 规则保护，仅留在本地供上传试听；脚本、MIDI、提示词与说明跟踪在 Git 中。

> **本地生成命令**：在仓库根目录执行 `python music/christmas-eve/build_christmas_refs.py` 即可重新生成第二、三版的全部 `Lead.wav`、`Preview.wav` 和 `.mid`。

## 12 月 24 日 · 实机采用

玩家提供的《Cozy Keepsake》长约 84 秒，沿用 001-D《晚安，明天见》的旋律。进入标题页先听它，等五只回家翻绘本、缝礼物、等钟响时再出现。下表按[实际切曲位置](../../game/snow_street/winter_music.gd)记录，配乐会给街机演奏让出声音。

| 片段 | 录音 |
| --- | --- |
| 翻开手帐、列采购单、分围巾、次晨出门 | Meadow Adventure |
| 田野集、便利店、看海报 | First Adventure |
| 标题、绘本、针线和钟声 | Cozy Keepsake |
| 在壁炉里找礼物 | Winter Music Box |
| 拆朋友的礼物和早餐 | Christmas Eve Keepsake |
| 看相册、把合影摆好 | Nostalgic Reprise |
| 灯下大排档 | Cozy Hearthside |

三首旧变奏的源文件在 `music/test/lyria_works/`，四首圣诞曲在 `music/christmas-eve/lyria/`。[制作脚本](../../tools/prepare_snow_audio.py)给四首圣诞曲各减 9.5 dB，转为双声道 44.1 kHz Ogg Vorbis。保留原录音，不用生成新曲即可试玩。

玩家确认本机 ACE-Step 1.5 已部署，允许项目有新曲需求时使用。入口为本机回环地址 `127.0.0.1:7860`，常用 Turbo 2B 和 LM 1.7B，另备 XL SFT 和 4B 语言模型。本轮未切模型、未用它替换成曲。下面是制作前的几种备选。

## 方案对照

| 路线 | 上传的参考 WAV | 调性 / 速度 / 时长 | 提示词文件 | 适合用途与说明 |
| --- | --- | --- | --- | --- |
| 01 复用主线 001-D | [D - See You Tomorrow - Lead.wav](../test/variations/D%20-%20See%20You%20Tomorrow%20-%20Lead.wav)（沿用已有文件） | G 大调 / 60 BPM / 85 秒 | [01-From-001D-Lyria.txt](01-From-001D-Lyria.txt) | 标题界面、拍合影、晚安雪夜。与主线《晚安，明天见》主题呼应。 |
| 02 原创《今晚，挤一挤》v4（最新） | `02-Cozy-Eve-v4-Lead.wav`（本地 [build_cozy_eve_v4.py](build_cozy_eve_v4.py) 生成） | C 大调 / 4/4 拍 / 100 BPM / 67.2 秒 | [02-Cozy-Eve-v4-Lyria.txt](02-Cozy-Eve-v4-Lyria.txt) | **主打抓耳版**：王道温暖进行（`Fmaj7 → G6 → Em7 → Am7`）+ 同音双敲切分三连模进，一听就会哼，完全避开 `001-D` 和儿歌感。 |
| 02 原创《今晚，挤一挤》v3（留档） | `02-Cozy-Eve-v3-Lead.wav`（本地 [build_cozy_eve_v3.py](build_cozy_eve_v3.py) 生成） | F 大调 / 3/4 拍 / 108 BPM / 60 秒 | [02-Cozy-Eve-v3-Lyria.txt](02-Cozy-Eve-v3-Lyria.txt) | 极简 3/4 拍小圆舞曲版，用户反馈效果一般，留档对照。 |
| 02 原创《今晚，挤一挤》v2（留档） | `02-Cozy-Eve-Lead.wav`（本地脚本生成） | D 大调 / 80 BPM / 78 秒 | [02-Cozy-Eve-Lyria.txt](02-Cozy-Eve-Lyria.txt) | 旧版“问—答”主题（用户反馈开头与 `001-D` 重合、结构偏复杂），仅留档对照。 |
| 02-纯文字直出 | **不上传参考音频** | D 大调 / 80 BPM / 约 90～120 秒 | [02-Cozy-Eve-TextOnly-Lyria.txt](02-Cozy-Eve-TextOnly-Lyria.txt) | 直接在 Flow Music 抽卡听全新圣诞旋律，适合与 02 参考版对比。 |
| 03 传统圣诞歌参考 | `03-We-Wish-Lead.wav`（本地脚本生成） | G 大调 / 120 BPM（3/4 拍）/ 54 秒 | [03-We-Wish-Lyria.txt](03-We-Wish-Lyria.txt) | 公有领域传统颂歌《We Wish You a Merry Christmas》简洁旋律，适合烤饼干/翻礼物等热闹时刻。 |

## 平台拦截提醒

- [music/README.md](../README.md#友谊地久天长与旋律-a--拦截记录及备用试验) 已记录：2026 年 12 月 18 日上传公有领域传统曲调《友谊地久天长》时，Google AI Studio 曾触发 `Request blocked due to copyright/recitation content`。
- **路线 03 也有可能触发同类拦截。** 若被拒，直接改用 **路线 01** 或 **路线 02 / 02-纯文字**，无需反复重试。

## 生成与导出建议

1. 在 Flow Music 里先听本地的 `*-Preview.wav` 确认旋律满意，再上传对应的纯净单旋律 `*-Lead.wav`（**不要上传 Preview 版**，避免和声干扰 Lyria 对主旋律的识别）。
2. 成品选 **WAV（48 kHz 立体声）** 下载，保存到本目录或告诉助手路径；后续接入 Godot 时会统一响度、修剪无缝循环并转 OGG 以控制 Windows / 安卓包体积。
3. 背景音乐已接入[五小只过圣诞](../../game/snow_street/life.tscn)，进入电玩城演奏时让出音乐声道，复测切回街道后的音量和续播。

## 原创版 02 v2 段落结构

主主题（D 大调简谱，每小节 3～4 个音、留出呼吸）：

- **问句**：`3. 2 1 5̣ | 6̣. 1 2— | 4. 3 2 6̣ | 1 7̣ 5̣—`
- **答句**：`3. 2 1 5̣ | 6̣. 7̣ 1. 3 | 4 3 2 7̣ | 1———`

| 时间 | 小节（4/4，80 BPM） | 内容 |
| --- | --- | --- |
| 0:00–0:06 | Bar 0–1 | 极简引子（轻轻点出主题前三音） |
| 0:06–0:30 | Bar 2–9 | 主主题 `A`（8 小节“问—答”，突出记忆点） |
| 0:30–0:54 | Bar 10–17 | 副歌 `B`（8 小节舒展长音，`G – D/F# – Em7 – A7`，0:45 抬到高点） |
| 0:54–1:18 | Bar 18–25 | 主题再现 `A'`（温暖回归，末小节 `Dmaj9` 余韵收尾） |
