# VirtualLab 开发约束

Phase 0–2 已提交。用户于 2026-10-09 授权 Phase 3，并追加仪表表盘特写、灯泡烧坏与单击闸刀需求。本次完成三接线柱双量程仪表、四端滑动变阻器和上述改进；随后用户授权修正刻度/端点、增加烧灯声效视觉/指针惯性与可选非理想模型，仍属 Phase 3 改进。提交并验收后停止，不自动进入 Phase 4 存档/课堂预设/撤销。

- Godot 4.7.2 Stable，GDScript 优先明确类型；Compatibility 必须可运行。
- 涉及 Godot 时先读 `.agents/skills/godot/SKILL.md`，根据任务加载相关参考。Skill 是外部开发工具，`.agents/.gdignore` 防止其模板被工程编译。
- Core 不依赖具体物理模块，Presentation 不写电路公式；求解器不得依赖场景。遵循 `docs/ARCHITECTURE.md`。
- 米制、+Y 向上、器材原点落在桌面。ID 不得依赖 NodePath、坐标或帧号。
- 新核心行为需有 GUT 真值/不变量断言。修改后运行 `python3 tools/verify.py --godot <4.7.2可执行文件>`，检查日志；未运行的检查不能宣称通过。
- GUI 改动启动可见窗口，实测鼠标/键盘并截图；真人课堂验收另列，不能以 headless 成功替代。
- 第三方固定版本与来源、保留许可证，更新 THIRD_PARTY.md；禁止 CDN、运行时网络下载及未授权素材。
- 不提交 `.godot`、`.tools`、临时日志/构建缓存、gda harness。gda daemon 验证后 stop + uninstall。
- 用户于 2026-10-09 验收 Phase 3 并明确授权导出 Windows exe、发布 GitHub Release；可发布 Phase 3 试用版。完整 Windows GUI、核显性能与课堂回归仍在 Phase 5 验收，不得用无界面检查代替。
- 用户追加统一接线/摆放、金属柱接线锚点、滑片拾取/流畅度和触屏交互改进。用户于2026-10-10进一步明确授权灵敏电流计、单刀双掷、LED、电动机/扇叶与布局改进；按当前授权实现这四类器材。继电器/电铃仍不提前开发，Windows实机与触屏人工验收仍需记录。
- 项目 Skills 依 Skill Creator 流程按实际阶段完善，规划见 docs/TOOLCHAIN.md；不提交空壳 Skill。

用户已明确改用十张实物商品图为主要外观依据，优先级高于旧教材 PDF。参见 docs/PRODUCT_MODEL_ACCEPTANCE.md；按图中标注尺寸校准仪表和变阻器，其余尺寸为原型估计。商品图仅内部参照，不直接作为纹理或发行素材。

后续追加六张近照（11–16）及用户明确的细节修订优先于之前的商品图：参见当前 PRODUCT_MODEL_ACCEPTANCE.md。

- 用户于2026-10-10追加全滑片拾取、动态铭牌、未通电指针、抗锯齿、哑光材质、默认温变灯泡、灯丝发光与电池极性标识；温变采用明确标注的稳态教学近似，保留恒阻选项。

- 用户于2026-10-10追加GPU优化、张力避让导线、闸刀拖动磁吸、电池短路/电表严重过载损坏及一键更换；教学风险阈值必须明示，理想短路不伪造电流或真实温度，G负向量程正常。验收见 docs/PERFORMANCE_AND_FAULTS.md。
