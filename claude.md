# claude.md — 项目设计目标与开发架构

### 正式高清二维大纲

默认 OutlinePage 加载 lib/presentation/outline/tree_scene/fidelity 内运行模块与 assets/tree_scene/fidelity 的 37 份资源，工具侧转导出同一份实现。业务只用真实 ID 和状态，导出验证见 test/presentation/fidelity_delivery_test.dart。

### 12 月 20 日 08:00 整应用交付

限时目标见 docs/superpowers/plans/2026-12-19-整应用限时交付.md。优先交付真实写作与持久化、正常入口高清大纲、可用 Android 和 Web，艺术参考与真机分项记录。旧计划的个别色差不再阻塞并行集成。基线 368 通过、11 跳过、2 失败。删除时在同一条 SQL 限定章与节都为空，文件库重开与归属等 24 项通过；已补 Android 回环联网权限并统一应用外显名称。双端待测。

> 维护规则（用户规定）：软件开发架构或设计目标出现变化时，必须同步维护本文件，
> 保证描述与最新代码一致。所有对话与代码注释使用中文。

## 一、软件设计目标

为**小说家**打造的手机 App（iOS + Android，Flutter 一套代码），核心价值：

1. **小说大纲整理**：以完整实时 3D 魔树可视化组织章 → 节两级大纲
2. **灵感随时记录**：任何界面双按钮（语音/文字）速记，灵感进入全局共享池
3. **写作无上限**：小节内灵感卡片字数不限，可直接写完整小说
4. **创作能量可视化**：首页真实 3D 星球（一球一书），灵感越多星球转得越快、星光越亮

约束：纯本地存储（SQLite），无账号无后端；语音识别用系统本地引擎。

完整交互规格见 `docs/superpowers/specs/2026-07-02-novel-app-design.md`（定稿，唯一权威）。

## 二、软件开发架构

### 技术栈
2026-10-28 用户确认：正式表现方向统一为高质量二维材质与空间动效，实时 3D 作为实验能力。本文后续历史实时 3D 描述以最新 AGENTS.md 和 DevelopmentPlan.md 为准，不作为强制交付要求。

- 框架：Flutter（Impeller 渲染）
- 状态管理：Riverpod
- 数据库：SQLite via drift（类型安全）
- 语音：speech_to_text 插件（双端系统本地引擎）
- **UI 表现层（改造中，见下）**：
  - 其他界面现状：
    FragmentShader 球面贴图星球、静态图星空、
    Container+阴影卡片；魔毯已升级为整条卷轴相框（2026-07-16 方案二整体化定稿：
    参考图抠像成透明中空 scroll_full.png 整体直用，相框覆最上层、挖空处透出
    真羊皮纸+活墨迹文字+活标题牌，整条卷轴悬浮真实地球之上、窗口内滚动，
    见 presentation/outline/scroll_carpet.dart:ScrollFrame）
  - 目标（2026-07-08 用户定稿）：**Flutter 应用壳 + 实时 3D/高级动画表现层**，
    首页星球/星空粒子/魔树/魔毯/卡堆/转场全部升级为真实 3D 或多层伪 3D 场景。
    主清单与执行顺序见 `docs/ui_review/2026-07-08-UI改造第一版清单.md`，
    技术选型结论见 `docs/ui_review/3D架构验证报告.md`
  - **大纲页魔树正式架构（2026-08-10 已接入并验收）**：Flutter 负责 drift/Riverpod
    业务真相与弹层，three.js r184 `WebGLRenderer` 负责完整实时 3D 魔树；主树
    使用 glTF 2.0/GLB 骨骼+形态键，章节枝和小节枝沿三维曲线实时生长，叶片
    使用实例化渲染，镜头在树的世界坐标中巡航，资产使用 KTX2/Meshopt 压缩；
    低性能设备使用由同一 GLB 渲染的 WebP 静态替身。照片帧、img2img、切片和
    二维卷须生产路线已经删除，source guard 禁止回流。
    规格与实施计划见 `docs/superpowers/specs/2026-08-10-完整实时3D魔树设计.md`
    和 `docs/superpowers/plans/2026-08-10-完整实时3D魔树全面整改.md`。

### 数据模型（4 张表）
```
novels        星球=小说   id, title, planet, sort_order, created_at
chapters      章          id, novel_id, title, sort_order
sections      节          id, chapter_id, title, sort_order
inspirations  灵感真身    id, content, created_at, updated_at,
                          section_id(NULL=在魔毯/非空=挂在小节), card_order
```
灵感生命周期由 `section_id` 单字段表达：入池 NULL → 拖入小节写 id → 删卡置回 NULL → 魔毯删除才 DELETE。

### 分层结构
```
lib/
├── core/            主题、常量（转速曲线、魔毯尺寸上下限）
├── data/            drift 数据库、仓库实现
├── domain/          实体 + 用例（业务规则唯一出口）
├── presentation/
│   ├── home/        星空、星球 Shader、环绕灵感轨道、星球切换
│   ├── outline/     实时 3D 魔树场景、章/节交互、灵感卷轴
│   ├── section/     信用卡卡堆、卡片包、全文编辑器
│   └── shared/      全局双速记按钮、灵感输入弹层
└── main.dart
```
依赖方向：presentation → domain → data（严禁反向）。

## 三、项目协作规约（摘要，全文见 PROJECT_RULES.md）

1. 对话、思考、代码注释、文档一律中文
2. 本文件在架构/目标变化时必须同步更新
3. 开发进度记录在 `DevelopmentPlan.md`，每完成一步立即更新
4. git 版本管理；**每次 commit 前必须执行 `bash scripts/update_code_map.sh` 更新代码地图**（详见 `.claude/skills/codegraph-map/SKILL.md`）
5. 接手项目先读：PROJECT_RULES.md → 本文件 → DevelopmentPlan.md → docs/CODE_MAP.md
