# VirtualLab 架构

Phase 0 仅建立可运行的通用实验桌与几何占位器材。Godot 4.7.2 Stable、GDScript 静态类型、Compatibility 渲染；一单位 = 一米，+Y 向上，器材原点位于桌面。

## 模块与依赖

| 模块 | 当前责任 | 依赖与后续边界 |
| --- | --- | --- |
| Core | `EquipmentDefinition`、`EquipmentState`、`LabSession`；器材注册实例、增删、位置、方向、选择、生命周期 | 不引用 Electricity 或 Presentation，不认识电阻、电压、模型节点 |
| Presentation | `laboratory.gd` 组合入口、原生 Control、LabWorld、OrbitCamera、EquipmentView、几何辅助与展示目录 | 读 Core，写入一律通过 LabSession；未来消费求解结果，不实现公式 |
| Electricity | Phase 1 开始实现端子、电气元件、拓扑、MNA、异常检测 | 仅依赖通用数据/数学；求解入口不接受 Node3D、材质、相机；独立 GUT 运行 |
| Persistence | Phase 4 实现 JSON 编解码、schema_version 和迁移 | 接收/返回数据，不直接控制三维节点；失败载入不得破坏当前实验 |

主题在根 Control 的 _ready 加载并注入，所有子 Control 继承；不使用首次导入前就加载字体的全局 project theme/custom，避免新检出的工程依赖字体缓存。

没有万能 autoload。根 Control 创建一个 LabSession 并注入 LabWorld；gda 的临时 harness 只用于开发验证，验收后卸载，不进入产品工程。

## 当前核心接口

- `EquipmentDefinition extends Resource`：kind（目录键）、display_name、footprint（米）、height（米）、color。目录与电气行为分离；本阶段的七种定义都只是占位展示。
- `EquipmentState extends RefCounted`：id（Crypto 生成 128 位、32 位 hex，创建后不变）、definition、position、yaw（弧度）。允许将来由载入器指定已有 ID。
- `LabSession.add_equipment / remove_equipment / move_equipment / rotate_equipment / select / reset` 是状态变更边界，提供 typed signal 通知视图和 UI。增删顺序保证 UI 不再持有已删除选择；删除和重置同时移除对应视图。
- `EquipmentView.setup / sync_state / set_selected / set_hovered` 只负责视觉。模型替换不更改实例 ID。
- `LabWorld.pick_equipment / table_point` 使用相机投影和独立拾取层 2；桌面网格和空间交叉无电气含义。
- `OrbitCamera.orbit / pan / zoom / reset_view` 限制距离、俯仰和焦点，避免翻转、无穷远和零距离。

桌面 1.8 × 1.0 m，最大 40 件；移动可重叠，边缘以旋转后的平面 AABB 限制。桌面 Y 固定为 0。鼠标抓取点保留偏移，经过侧栏释放后清除拖动状态。选中和悬停用不同色底板反馈。UI 面板可滚动；模型有静态碰撞盒，只用于拾取，不模拟动力学。

## 后续接口约束（没有提前实现）

Phase 1 端子键由器材定义给出（例如 A、B、C、D），实例端子 ID 采用稳定实例 ID + 本地键，禁止 NodePath 或位置生成电气身份。端子定义包含局部坐标和预留连接类型。导线有独立 ID、两端 terminal_id、颜色与视觉控制点；电气拓扑只读端点 ID，交叉不连接，多根导线可落在同一端子。

求解接口约定输入为电气器件/节点 DTO，输出为有限数值及结构化诊断；拓扑与数值模型独立于渲染。四端滑动变阻器的实际端子与滑片位置必须参与模型，不能降为假两端器件。

未来存档最外层包含 schema_version、实验模块键、设备状态与导线端点；使用相同实例/端子 ID 恢复，不保存引擎临时 object ID。版本迁移单独测试。当前没有保存/读取按钮，避免误导课堂使用者。

## 验证

GUT：Core 状态不变量与 Production 场景集成测试。Python `tools/verify.py`：版本、导入、Skill lint、全量编译/加载、第一方场景实例化、GUT JUnit、实际 headless boot。任何引擎 ERROR/WARNING 都会失败，不能只检查退出码。GUT 自身的 editor loader 模板有意使用占位 Resource，由框架加载流程修复，因此全依赖验证使用 load-only；所有第一方场景仍完整实例化，完整测试实际运行。

真人鼠标验收独立记录；合成输入、截图和单元测试不能作为用户验收的替代。
