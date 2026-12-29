---
name: fft-cover-architecture
description: 傅立叶指针项目架构事实：画布坐标系与性能、存档键与无尽模式语义、结算判定、声音引擎边界、浏览器验证与 e2e。触发：改引擎、画布绘制、存档、无尽模式、结算、音频合成或浏览器验证时加载。UI 视觉与交互设计以 Figma 和项目设计稿为准。
---

# 傅立叶指针 · 项目架构事实

本 skill 只保留实现架构、运行时约束和验证判据。视觉、布局、组件尺寸与交互设计不以 skill 维护。

## 画布与性能

- **逻辑空间与补偿**：SIZE=640 映射到 canvas CSS 宽度，物理尺寸 = 逻辑 × (shownW/640)；
  `canvasK() = min(1.6, max(1, SIZE/shownW))`，文本/点/框用 `canvasFont(px)` 反向补偿，上限 1.6。
  补偿分三类：①状态/信息全额补偿；②信息图形只保物理底线（`lineW` ≥1.2px）；③容差圆与网格不补偿。
- **禁用 `shadowBlur`**：辉光走 `glowDot()` + 渐变缓存（`glowCache`）；`measureText` 走 `measureW()` 缓存。
  粒子/星尘总数 ≤60。
- **性能三招**（`Stage.svelte`）：静态背景烘焙到一个离屏 canvas；缓存天空/星云/星盘辉光渐变；非运行态限制到 30fps，运行态保持 60fps。
- 帧率/活跃度/CPU 归因、TDZ 白屏与浏览器测量口径见 `references/browser-probes.md`。

## 存档与玩法语义

存档键见 `src/lib/game/constants.ts`，分组与持久化见 `src/lib/game/save.ts`：

| 键 | 内容 |
| --- | --- |
| `fft-pointers-endless-v1` | 无尽最佳与进行中一局 |
| `fft-pointers-clear-v1` | 各关最快全清秒数（键名是单数 `clear`） |
| `fft-pointers-best-v1` / `best-score-v1` | 各关星级 / 最佳分 |
| `fft-pointers-best-run-v1` | 个人最佳那局 |
| `fft-pointers-last-level-v1` / `last-custom-v1` | 常规 / 创作关续玩 |
| `fft-pointers-diff-v1` | 随机关难度偏好，清进度时保留 |

- 无尽模式波次难度由 `endlessDiff(wave)` 决定；过波线为收集 ≥35%。`resumeEndlessRun()` 按 seed 恢复当前波，且优先于常规续玩。
- “新纪录”只在已有正数纪录被打破时点亮；首局只建立基准。每日/每周必须先算 `newRecord` 再写 `dailyBest`。
- 新公告/周赛/分享、挑战好友与结算边界见 `references/gameplay-and-save.md`。
- 新增 localStorage 键必须登记进 `SAVE_KEYS` / `PREF_KEYS`；自由文本与数字需用 `readJson` / `writeJson` 安全读写。

## 音频与合成器

- 实际发声音高 ≤700 Hz；环境音取音靠音量衰减，指针声部超限降八度。
- 指针声部使用排程的风铃脉冲，不加持续振荡器；环境音保持稀疏、短促，不加长混响和连续噪声层。
- 合成器每行是单侧复向量 `mag·e^(i(kt+φ))`；±k 成对相加才构成实曲线。草稿/邀请码/引擎统一支持 k∈[-10,10]。

## 浏览器验证与 e2e

- 交互式操作走当前 harness 的原生浏览器能力；脚本化断言使用项目声明的上游 `agent-browser`，按它随版本发布的说明管理 session/profile。任务结束只关闭本次创建的 session。
- 端到端两段脚本由 `scripts/e2e-smoke.sh` 统一创建并清理会话；CI 负责 `pnpm check`、测试、构建和 preview 冒烟，本地不用重复全套门禁。
- 页面白屏先确认 dev server 与 browser session 存活，再读取 console/error 和实际 DOM；不要只凭退出码或构建成功下结论。
- 量尺与 CPU 归因方法见 `references/browser-probes.md`。

## 已知限制

- 上游 `agent-browser` 长会话连续执行多步 e2e 不稳定；每次运行创建唯一 session，并由 runner 在正常、异常和信号退出时关闭。

## references

- `references/gameplay-and-save.md`：存档键全表、无尽语义、结算判定、分享与邀请码。
- `references/browser-probes.md`：浏览器测量、CDP 与 e2e 细节。
