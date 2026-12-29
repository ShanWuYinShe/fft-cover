# 浏览器验证、量尺与 CPU 归因

本文件是 SKILL.md「浏览器验证与 e2e」的细节与实测陷阱。视觉、布局与交互规范不在 skill 维护，以当前 Figma 稿与项目设计文档为准。

## 浏览器入口

- 交互式操作走当前 harness 的原生浏览器/CUA；可重复脚本断言使用上游 `agent-browser` CLI。不要自建 CDP 截图管线，也不要维护全机共享 owner；`.workwork/` 下的临时脚本只作本次任务证据。
- 每次自动化使用唯一的 `--session <名>`；用例或脚本结束只执行 `agent-browser --session <名> close` 关闭自己的会话，不调用 `close --all`。端到端两段冒烟统一用 `scripts/e2e-smoke.sh`。
- 常用：`agent-browser --session <名> set viewport 1440 900` → `open <url>` → `wait --fn "!!document.querySelector('canvas')"` → `screenshot --if-changed name.png`；量指标用 `eval "<表达式>"`（结果自己解析）。
- 受沙盒限制导致 `~/.agent-browser` 不可写时，按当前 harness 的目录放行或提权机制处理，不重定向 `HOME`，也不关闭 Chrome 原生沙盒。

## 量尺脚本与基线

- **量尺脚本不在库内**：用上游 `agent-browser eval` 临时写，量画布尺寸、覆盖比例、横向溢出和滚动状态（`getBoundingClientRect` + 命中测试），结果落 `.workwork/`。
- **对比度与遮挡**：逐元素取值并跳过被遮挡元素；用 `document.elementFromPoint` 在画布采样确认顶层元素，不能只凭截图判断无浮层。
- **eval 模拟点击在 Drawer 隐藏态不可靠**：星图抽屉关着时，折叠条里的「创作星轨」按钮 `click()` 触发 handler 但界面无反应
  （Drawer 挂载条件未知，clicked:true 假阳性）——要测真实路径就先重开抽屉再点；深流程界面留给 Playwright 立项。
- **量遮挡要按「画布面积占比」而不是「有没有重叠」**：同一浮层在小、大画布上的实际影响不同。

## CDP 侧验证手法（agent-browser 内 eval 可用时）

- **:focus-visible 的确定性验证**：截图没法表达焦点态，用 CDP 强制伪类 + 读计算属性：
  `DOM.getDocument` → `DOM.querySelector` → `CSS.forcePseudoState`（`forcedPseudoClasses: ['focus-visible']`）→
  `DOM.resolveNode` + `Runtime.callFunctionOn` 返回 `backgroundColor/boxShadow/color/…` 前后对比。
- **渲染复核的探测法**：截图看着「画布变暗了」不要凭肉眼断定，用 `document.elementFromPoint` 在画布四个采样点取顶层元素——
  返回 `CANVAS` 且 `filter:none` 就说明没有浮层遮挡。同理，缩略图里的中文看起来像乱码时，先取 `textContent` 核对，别急着报 bug。
- **后台标签与 rAF**：Chrome 对后台标签节流 rAF（实测 hidden tab 3 秒 0 帧），测量前必须把标签置前台/活动。
- **eval 长脚本不可靠**：上游 agent-browser 对长 await 的 eval 有超时/不可靠问题，用两段式（先装状态/监听器，再读取）；
  Svelte 状态更新在微任务批量刷 DOM，点击后同 tick 读到的还是旧值，要等两个 rAF 再断言。
- **按文本找按钮必须先去空白**：中文按钮的视觉文本带字间空格（textContent 是「继 续 旋 转」），
  `b.textContent.includes('继续旋转')` 恒不命中；且 `find(...)?.click()` 静默落空、自己拼的返回字符串照常打印，极易误判已点击。
  正确写法：`[...document.querySelectorAll('button')].find(b => b.textContent.replace(/\s/g, '').includes('继续旋转'))?.click()`。
- **沙盒可能拒 `ps`**（如报 `/bin/ps: Operation not permitted` 时）：查监听进程用 `lsof -nP -iTCP:<port> -sTCP:LISTEN`；
  确认某进程是不是自己起的用 `lsof -a -p <pid> -d cwd -Fn`（看 cwd）或 `lsof -a -p <pid> -Fn | grep <profile 目录名>`。
  **清理只 kill 自己起的**（按端口逐个核对），别人的实例（如用户自己跑着的 dev server）原样留着。
- **worktree 内不要软链 `node_modules` 进提交视野**：`.gitignore` 的 `node_modules/` 只匹配真目录、不匹配软链；提交前删除该软链，需要依赖时在 worktree 内重新安装。
  清理 worktree 前**先 `rm` 这个软链**（删软链不会动主树），否则 `git worktree remove` 会因未跟踪文件失败，而 `--force` 有删穿主树依赖的风险。
  **`git add -A` 也会把软链带进提交**——
  **规定动作顺序：验证完成 → `rm node_modules`（软链）→ 再 `git add -A && git commit`**，把删软链放在提交命令**之前**，
  不要依赖提交后核对；提交命令里顺带 `git status --short | grep node_modules && exit 1` 做闸。
  判据：软链一旦被提交并在他处检出，会**覆盖主树真实依赖目录**（自引用循环链、依赖全失）；main 不许改写历史，坏 blob 永久留在旧 commit，只能 `rm` 软链 + `pnpm install` + `git rm --cached` 补救。

## CPU 与渲染归因

- **不要自起带 `--disable-gpu` 的 headless Chrome**：软件光栅会让活动标签的整棵 Chrome 进程树 CPU 占用成倍上升。脚本化验证统一用上游 `agent-browser` 启动独立实例，不要自己带 flags 起 Chrome。
- 测 CPU 要统计整棵 Chrome 进程树，不只看主进程；固定场景和固定时长，用 CDP `Performance.getMetrics` 的 TaskDuration 差值，不拿 `ps pcpu` 瞬时值下结论。
- 隐藏标签会被浏览器节流 rAF，但会保留内存；不要把后台标签泄漏当作 CPU 问题。

## e2e 冒烟

详见 `scripts/e2e-smoke.md`。关键：必须跑 dev server（动态 import 源码在 preview 不可用）；seg1 结果落 `sessionStorage['__e2eSeg1']`；
每次运行用全新会话（长会话劣化）；「🎨 创作星轨」在「每日一练与无尽演武」折叠条内。
- **eval 空输出/页面空白的第一排查项：dev server 是否存活**——dev server 死亡后，页面的动态 import（如 e2e 脚本开头的
  `await import('/src/…')`）会**永久挂起**、新导航报 `ERR_CONNECTION_REFUSED`——会话劣化与 server 死亡症状叠加时，
  先 `lsof -iTCP:<port>` 验存活（dev server 可能静默退出，重启即愈）。agent-browser 通用约定见用户级 `toolchain-setup` skill。
