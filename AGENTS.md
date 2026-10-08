# VirtualLab 开发约束

Phase 0 外观与交互、Phase 1 独立求解器已完成。用户于 2026-10-08 授权继续 Phase 2：基础器材自由接线、开关动作、灯泡反馈。每阶段提交、更新 CHANGELOG 与验收说明，完成后停止等待验收。本次不进入 Phase 3 仪表/变阻器交互或 Phase 4 存档。已有先进器材只保留外观。

- Godot 4.7.2 Stable，GDScript 优先明确类型；Compatibility 必须可运行。
- 涉及 Godot 时先读 `.agents/skills/godot/SKILL.md`，根据任务加载相关参考。Skill 是外部开发工具，`.agents/.gdignore` 防止其模板被工程编译。
- Core 不依赖具体物理模块，Presentation 不写电路公式；求解器不得依赖场景。遵循 `docs/ARCHITECTURE.md`。
- 米制、+Y 向上、器材原点落在桌面。ID 不得依赖 NodePath、坐标或帧号。
- 新核心行为需有 GUT 真值/不变量断言。修改后运行 `python3 tools/verify.py --godot <4.7.2可执行文件>`，检查日志；未运行的检查不能宣称通过。
- GUI 改动启动可见窗口，实测鼠标/键盘并截图；真人课堂验收另列，不能以 headless 成功替代。
- 第三方固定版本与来源、保留许可证，更新 THIRD_PARTY.md；禁止 CDN、运行时网络下载及未授权素材。
- 不提交 `.godot`、`.tools`、临时日志/构建缓存、gda harness。gda daemon 验证后 stop + uninstall。
- Windows 导出、核显性能与离线便携程序在 Phase 5 验收，不得提前声称通过。
- 项目 Skills 依 Skill Creator 流程按实际阶段完善，规划见 docs/TOOLCHAIN.md；不提交空壳 Skill。

用户已明确改用十张实物商品图为主要外观依据，优先级高于旧教材 PDF。参见 docs/PRODUCT_MODEL_ACCEPTANCE.md；按图中标注尺寸校准仪表和变阻器，其余尺寸为原型估计。商品图仅内部参照，不直接作为纹理或发行素材。

后续追加六张近照（11–16）及用户明确的细节修订优先于之前的商品图：参见当前 PRODUCT_MODEL_ACCEPTANCE.md。
