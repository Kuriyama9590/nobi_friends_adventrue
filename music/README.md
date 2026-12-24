# 音乐素材库

## 12 月 24 日 · 五小只过圣诞

主旋律的三个旧版本和四首圣诞新曲已经接进圣诞小屋。标题页和睡前用玩家送来的《Cozy Keepsake》，散步、出门采购和次晨看相册能听到熟悉的变奏。选曲、入点和本地工具见[圣诞小屋配乐](christmas-eve/README.md)。以下冻结记录保留当时的取舍。

## 2026 年 12 月 18 日冻结记录（2026 年 12 月 19 日已解除冻结）

**2026 年 12 月 19 日解除冻结，继续推进 001。** 保留 12 月 18 日全部版本与以下取舍。刻龙战中，[《无论多少次》的变奏](001-E/README.md)只用于转场、情感释放与战斗收尾。初战和正面鏖战都不用，打出卡牌不自动触发音乐。具体切点和采用哪段录音尚未定，未接入 Godot。下方试验按当时方案留档。

| 曲目 | 冻结时的取舍 |
| --- | --- |
| 001-A《山坡那边》 | Meadow Adventure 适合温暖的日常探索。 |
| 001-B《我想送送他们》 | Nostalgic Reprise 获得好评，保留作草地回望候选。 |
| 001-C《第一次出发！》 | 优先保留 First Adventure，Tiny Adventure 舞曲版留作对照。 |
| 001-D《晚安，明天见》 | 保留本地试听、单旋律与提示词，未确认最终编曲。 |
| 001-E《无论多少次》 | 12 月 19 日启动 [v2 重做版](001-E/v2/README.md)（钢琴 + 弦乐 + 圆号/木管，84 秒，零电子鼓，待试听与 Lyria 4 生成）。旧版 Final Encounter、01～03 与整曲拼接保留对照，停止沿用旧鏖战方案。 |

本地冻结目录为 `参考资料/音乐冻结/2026-12-18/`，内含快照及 SHA-256 清单。原文件位置和名称不变。

**本地听感参考**　《刻竜 ～Kokuryu～》原件与来源说明存于 `参考资料/用户提供/音乐/刻竜/`，不随 Git 分发。见[曲目资料与官方试听](../docs/世界观讨论稿-刻龙的钟与四玫瑰.md#刻龙的两首曲子)。

先用单旋律录音核对曲调，再试场景编曲。收录曲调不代表游戏已选用。试听生成物放在 `test/`，核对过的参考素材放在 `library/`。

## Lyria 4 试验记录

### 刻龙决战 · 早期转场试验存档

以下是被替代的旧方案。用户认为《Final Encounter》作为决战曲少了紧张感和史诗感，后来决定只在转场、情感释放和战斗收尾使用主题变奏。

| 旧用途 | 试听与参考 | 当时的试验安排 |
| --- | --- | --- |
| 鏖战 | [《逆着时针》本地试编](test/variations/E3%20-%20Against%20the%20Clock.mp3) · [循环 WAV](test/variations/E3%20-%20Against%20the%20Clock%20-%20Loop.wav) | 打出「无论多少次」进入最强形态后，四人迎战刻龙，Yesbi 组织场外救援。切换角色时音乐继续，保留刻龙的低音回应。 |
| 胜势 | [《Final Encounter》Lyria 成品](test/lyria_works/Final%20Encounter.mp3) | 救援接通、四位伙伴突破防御，胜负已分时，接入原曲约 0:24 的主题。之后刻龙认输并交出完整能力。 |
| 转场试听 | [《突破防御》试剪](test/variations/Breakthrough%20-%20Transition.mp3) | 取鏖战版 0:36～0:48，约第 12 秒切入《Final Encounter》的 0:24。实际触发跟随玩家行动，曲中秒数只供试听。 |

**旧稿**　[鏖战参考 WAV](test/variations/E3%20-%20Against%20the%20Clock%20-%20Guide.wav)与[英文提示词](test/variations/E3%20-%20Lyria.txt)仅供复盘。史诗交响版未采用。

### 001-C、D、E · 同一旋律的三种用法

2026 年 12 月 18 日，用户认为《第一次出发！》效果很好，比舞曲版更合适。按文件名和生成顺序暂把 [First Adventure](test/lyria_works/First%20Adventure.mp3) 对应到 001-C，保留 [Tiny Adventure](test/lyria_works/Tiny%20Adventure.mp3) 作舞曲对照。早期的「旋律 C」指《山坡那边》旋律稿，001-C 指这一版编曲。

| 曲目 | 直接试听 | 上传 Lyria 的单旋律 WAV | 英文提示词 |
| --- | --- | --- | --- |
| 001-C《第一次出发！》 | [Lyria 成品，49 秒](test/lyria_works/First%20Adventure.mp3) | [120 BPM](test/First%20Steps%20-%20Lead%20120.wav) | 已生成，保留两版作对照 |
| 001-D《晚安，明天见》 | [本地试编，85 秒](test/variations/D%20-%20See%20You%20Tomorrow.mp3) | [八音盒旋律](test/variations/D%20-%20See%20You%20Tomorrow%20-%20Lead.wav) | [复制 D 提示词](test/variations/D%20-%20Lyria.txt) |
| 001-E《无论多少次》 | [本地试编，69 秒](test/variations/E%20-%20No%20Matter%20How%20Many%20Times.mp3) | [战斗旋律](test/variations/E%20-%20No%20Matter%20How%20Many%20Times%20-%20Lead.wav) | [复制 E 提示词](test/variations/E%20-%20Lyria.txt) |

D、E 的 MP3 是用合成乐器做的编曲提案。给 Lyria 直接编曲时，每次上传一份对应的 WAV，粘贴同一行的提示词。

- **D**　60 BPM，保留原稿的 71 个音，把成对的短音处理成前长后短。第 48 秒回到开头，最后留出八音盒的余响。
- **E 早期试编**　开头钢琴弹出第一次出发的乐句。第 24 秒主题以 80 BPM 的速度回归，鼓组按 160 BPM 推进。第 48 秒旋律也加快一倍。这份试编只保留作对照。

### 《山坡那边》A 版与回望版 · 已生成

2026 年 12 月 18 日，用户觉得 A 版轻松温馨，适合探索中的日常，第一次出发还欠一点欢快。回望版「效果非常好」。两版以[旋律 C 单旋律稿](test/Nobi%20-%20Over%20the%20Hill%20-%20Lead.wav)为对照。中文名及场景用途仍是提案。

| 试听 | 0:30 主题回来时 |
| --- | --- |
| [A 版 Meadow Adventure](test/lyria_works/Meadow%20Adventure.mp3) | 高八度更突出。先试配在草地上走走停停、沿河探索的日常。 |
| [回望版 Nostalgic Reprise](test/lyria_works/Nostalgic%20Reprise.mp3) | 开头的 D4、G4、B4 仍在原音区。约 0:48 落在 G 上，尾音渐弱到约 0:56。可试配回望过去的五小只。 |
| [转场试剪 · 从出发到回望](test/Over%20the%20Hill%20-%20Then%20and%20Now.mp3) | 利用两版共有的长音，在 28.31 至 29.15 秒之间从 A 版渐变到回望版。仅供比较，游戏里仍由玩家决定何时继续走。 |

**A 版与参考稿的对照**

| 成品位置 | 对照结果 |
| --- | --- |
| 0:00～0:20 | 开头 29 个音的主要音高与参考稿一致。 |
| 0:20～0:30 | 过渡句中，约 20.4 秒处的 A4 在成品中更像前一个 G4 的延续。 |
| 0:30～0:50 | 主题再次出现，29 个音的音名和顺序与开头相同，最突出的音高高了一个八度。 |

按参考稿 71 个音符的时间位置，对照成品中 A3 至 F6 范围内最强的频谱峰。忽略八度时，70 个位置的音名一致。混音中的高八度也可能来自乐器叠奏或泛音。这次结果支持继续试用原创单旋律做编曲参考，尚未验证其他旋律能否稳定复现。

### 第一次出发 · 早期节奏试验

对照快门响完、伙伴们往坡上跑的动作。两段都取 A 版开头，保留音高，速度从 96 提到 120 BPM，时长 16 秒，综合响度约为 −17 LUFS。

- [只提速](test/First%20Steps%20-%20Tempo.mp3)用来听单改速度能否带出起跑的感觉。
- [提速加拨弦和轻打击](test/First%20Steps%20-%20Skip.mp3)让伴奏在弱拍跳起来，主旋律停留时加几声回应。留意开头是否更想跟着跑，主旋律是否依然清楚。
- [Lyria 单旋律参考](test/First%20Steps%20-%20Lead%20120.wav)是另做的 49 秒编曲底稿。前 40 秒沿用原稿音序，缩短持音，留出伴奏回应的空隙。最后四小节再唱一次主题开头并收束。

### 《友谊地久天长》与旋律 A · 拦截记录及备用试验

2026 年 12 月 18 日，在 Google AI Studio 尝试《友谊地久天长》时收到 `Request blocked due to copyright/recitation content`。具体上传版本和触发环节未知。传统曲调的版权状态与平台是否接受请求要分别核对。暂留 MIDI 供本地编曲，下方提示词存档备查。

**待测的原创样本**　[旋律 A · 80 BPM，48 秒 WAV](test/Nobi%20-%20Hook%20A%20-%2080%20BPM.wav) 用此前独立写的 A 段，每 12 秒重复一次，共四遍。对照标准版时保持调性、速度、音色和总时长一致。若能生成，再听每遍开头是否保留了原来的三个音。

```text
Arrange this original 48-second keyboard sketch. Keep the keyboard as the lead throughout all four repetitions. Add only quiet nylon-string guitar chords underneath. D major, 80 BPM. Instrumental only.
```

## 001　友谊地久天长 · Auld Lang Syne

**已备参考旋律，场景用途为提案。** 苏格兰传统曲调，D 大调，4/4 拍，弱起。每轮 64 拍，主歌与副歌各 32 拍。用程序合成单音键盘声，无人声、和弦、节拍器或前奏。

| 本地参考 | 段落位置 | 试听目的 |
| --- | --- | --- |
| [80 BPM · WAV](library/auld-lang-syne/Auld-Lang-Syne-D-80.wav) | 0 秒开始，24 秒进副歌，48 秒结束 | 首次测试，原旋律上只加吉他 |
| [100 BPM · MP3](library/auld-lang-syne/Auld-Lang-Syne-D-100.mp3) | 19.2 秒进副歌，38.4 秒从头再奏，57.6 秒再进副歌，76.8 秒结束 | 草地出发。第二遍才加拨弦，听旋律会不会被盖住 |
| [68 BPM · MP3](library/auld-lang-syne/Auld-Lang-Syne-D-68.mp3) | 约 28.24 秒进副歌，56.47 秒结束 | 草地告别。副歌进大提琴，结尾回到键盘独奏 |

[可编辑 MIDI · 80 BPM](library/auld-lang-syne/Auld-Lang-Syne-D-80.mid) 用于修改旋律或速度。第一拍是弱起，导入编曲软件时可把第一个音放在预备小节第 4 拍。给 Lyria 上传上表的音频。

### 原试验方案存档 · 第一遍只加伴奏

在支持上传音频的 Lyria 4 界面附上 80 BPM 的 WAV，配合下面的提示词。Google 的[纯器乐参考说明](https://ai.google.dev/gemini-api/docs/music-generation#audio-reference)区分了借用风格和直接编曲。直接编曲跟随上传音频的时间线，逐音保留的程度仍要试听。

```text
Arrange the uploaded instrumental directly on its exact 48-second timeline.
Keep the existing keyboard recording audible and unchanged as the only lead from start to finish. Preserve every note, onset, pause and held note, including the pickup at 0:00 and the refrain at 0:24.
Add only quiet nylon-string guitar chords underneath. Warm, intimate, and gently flowing. Keep D major and 80 BPM. No intro, extra melody, fills, vocals, key changes or extension.
```

先对照开头 6 秒，再对照 24 至 30 秒。能跟着原曲从同一个音起唱、在同一处换气，才继续加乐器。若生成结果换了主旋律，先保留原始键盘轨，只用生成的伴奏分轨混音。能否单独导出伴奏取决于所用界面。

### 另两版的提示词

**草地出发**　上传 100 BPM 版本。

```text
Arrange this uploaded instrumental directly. Keep the original keyboard melody intact and clearly audible for both passes on the exact 76.8-second timeline, D major, 100 BPM. Add a gentle acoustic guitar pulse. When the tune repeats at 0:38.4, add playful pizzicato cello underneath. Five little friends set out across a sunny meadow. No new theme, countermelody, intro, modulation or vocals.
```

**草地告别**　上传 68 BPM 版本。

```text
Build a sparse accompaniment around the uploaded keyboard recording on its exact timeline. Keep the original lead unchanged, D major, 68 BPM. Leave the opening exposed. At the refrain around 0:28, bring in a soft cello playing long low supporting notes. Let it fall away for the final phrase. A fond farewell on a sunny hillside. No new melody, extra bars, percussion or vocals.
```

### 版本与来源

2026 年 12 月 18 日核对。[Hymnary 曲调目录](https://hymnary.org/tune/auld_lang_syne)标注传统曲调为公有领域，开头音级为 `51113 21231 13566`。[The Session 的民间谱例](https://thesession.org/tunes/12441)可对照主副歌与不同版本的经过音。本库用简洁唱法，主歌第二小节末尾的 Mi 持续一拍，省去部分谱例中紧接的 Re。全曲每轮 56 个音。音频和 MIDI 据传统旋律自行制作，未采样现成录音。现代编曲、歌词译本和生成音频的使用条件另核。

## 待查曲目

| 曲调 | 想试的场景 | 收录前要查的内容 |
| --- | --- | --- |
| 《红河谷》Red River Valley | 渡船与河岸 | 确认传统曲谱版本和来源 |
| 《绿袖子》Greensleeves | 城堡的夜晚 | 对照不同版本的音阶与节奏 |
| 《牧场上的家》Home on the Range | 原野与营地 | 查早期旋律谱，区分后来的编曲 |
