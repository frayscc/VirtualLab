# VirtualLab 架构

Phase 0 建立可运行的通用实验桌及用户验收的实物参考器材。Phase 1 新增独立电路模块，Phase 2 通过适配层接入基础三维器材。Godot 4.7.2 Stable、GDScript 静态类型、Compatibility 渲染；一单位 = 一米，+Y 向上，器材原点位于桌面。

## 模块与依赖

| 模块 | 当前责任 | 依赖与后续边界 |
| --- | --- | --- |
| Core | `EquipmentDefinition`、`EquipmentState`、`LabSession`；器材注册实例、增删、位置、方向、选择、生命周期 | 不引用 Electricity 或 Presentation，不认识电阻、电压、模型节点 |
| Presentation | `laboratory.gd` 组合入口、原生 Control、LabWorld、OrbitCamera、EquipmentView、几何辅助与展示目录 | 读 Core，几何写入 LabSession，电气写入 ElectricitySession；消费求解结果，不实现公式 |
| Electricity | CircuitData/Component、CircuitTopology、DCSolver、DenseLinearSystem、CircuitResult | 求解器仅依赖数据/数学；ElectricitySession 观察 Core 信号，不接受 Node3D、材质、相机；独立 GUT 运行。详见 ELECTRICITY.md |
| Persistence | Phase 4 实现 JSON 编解码、schema_version 和迁移 | 接收/返回数据，不直接控制三维节点；失败载入不得破坏当前实验 |

主题在根 Control 的 _ready 加载并注入，所有子 Control 继承；不使用首次导入前就加载字体的全局 project theme/custom，避免新检出的工程依赖字体缓存。

没有万能 autoload。根 Control 创建 LabSession 和 ElectricitySession 并注入 LabWorld；gda 的临时 harness 只用于开发验证，验收后卸载，不进入产品工程。

## 当前核心接口

- `EquipmentDefinition extends Resource`：kind（目录键）、display_name、footprint（米）、height（米）、color。目录与电气行为分离；七种定义使用实物 GLB；Phase 2 仅四类绑定电气模型。
- `EquipmentState extends RefCounted`：id（Crypto 生成 128 位、32 位 hex，创建后不变）、definition、position、yaw（弧度）。允许将来由载入器指定已有 ID。
- `LabSession.add_equipment / remove_equipment / move_equipment / rotate_equipment / select / reset` 是状态变更边界，提供 typed signal 通知视图和 UI。增删顺序保证 UI 不再持有已删除选择；删除和重置同时移除对应视图。
- `EquipmentView.setup / sync_state / set_selected / set_hovered` 只负责视觉。模型替换不更改实例 ID。
- `LabWorld.pick_equipment / table_point` 使用相机投影和独立拾取层 2；桌面网格和空间交叉无电气含义。
- `OrbitCamera.orbit / pan / zoom / reset_view` 限制距离、俯仰和焦点，避免翻转、无穷远和零距离。

桌面 1.8 × 1.0 m，最大 40 件；移动可重叠，边缘以旋转后的平面 AABB 限制。桌面 Y 固定为 0。鼠标抓取点保留偏移，经过侧栏释放后清除拖动状态。选中和悬停用不同色底板反馈。UI 面板可滚动；模型有静态碰撞盒，只用于拾取，不模拟动力学。

## 电路接口与后续边界

Phase 1 电气端子 ID 已采用稳定实例 ID + :: + 本地键，禁止 NodePath 或位置生成身份。CircuitData 导线有独立 ID、两端 terminal_id、颜色；交叉不连接，多根导线可落在同一端子。局部空间坐标由 GLB 命名锚点与 TerminalView 提供，WireView 单独维护曲线，求解模块不读取这些视觉信息。

求解入口 DCSolver.solve(CircuitData) 返回 CircuitResult：有限数值或 null（未知）及结构化诊断；拓扑与数值模型独立于渲染。四端滑动变阻器的两段电阻和金属杆节点均参与拓扑。具体单位、符号、默认参数和数值限制见 [电路接口](ELECTRICITY.md)。

未来存档最外层包含 schema_version、实验模块键、设备状态与导线端点；使用相同实例/端子 ID 恢复，不保存引擎临时 object ID。版本迁移单独测试。当前没有保存/读取按钮，避免误导课堂使用者。

## 验证

GUT：Core 状态不变量与 Production 场景集成测试。Python `tools/verify.py`：版本、导入、Skill lint、全量编译/加载、第一方场景实例化、GUT JUnit、实际 headless boot。任何引擎 ERROR/WARNING 都会失败，不能只检查退出码。GUT 自身的 editor loader 模板有意使用占位 Resource，由框架加载流程修复，因此全依赖验证使用 load-only；所有第一方场景仍完整实例化，完整测试实际运行。

真人鼠标验收独立记录；合成输入、截图和单元测试不能作为用户验收的替代。

## Phase 2 场景适配

`ElectricitySession.bind_session` 观察 Core 增删与电池变体；只有 supply/bulb/switch/resistor 生成 CircuitComponent。静态端子映射将实物 positive/negative、left/right 键绑定 p/n、a/b。接线柱锚点取模型命名节点，电池重建使用通配前缀兼容 1–4 节；身份始终是实例 ID + 本地键。

`connect_terminals/remove_wire/set_parameter/toggle_switch` 标记 dirty；组合入口每帧 `flush`，一次解算合并多次电气变更。移动和旋转只更新视图/曲线，不求解。器材删除由 CircuitData 清除关联导线，再同步视图。result_changed 将结果交给灯泡显示，错误/未知亮度清零，避免保留旧示数。

`LabWorld` 实现摆放/接线模式、14px 端子吸附、8px 曲线选择、悬停/选中/预览反馈。`WireView` 的 24 段、8 边管状二次曲线由端点世界坐标生成，表面交叉没有接线语义；颜色仅显示。当前曲线控制点自动生成，未提供手动改线形或重新拖动某端（删除重接即可）。贴近或遮挡的接线柱需先放大/调整视角。

`EquipmentView` 只施加开关枢轴角度、亮度 0–1 的材质和灯光映射；额定功率与亮度计算仍在求解模块。每个灯泡有独立材质与光源。仪表与滑动变阻器在 Phase 3 接入，不向用户提供假指针或假接线。
