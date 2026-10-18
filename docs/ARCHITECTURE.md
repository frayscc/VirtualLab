# VirtualLab 架构

Phase 0 建立可运行的通用实验桌及用户验收的实物参考器材。Phase 1 新增独立电路模块，Phase 2 通过适配层接入基础三维器材，Phase 3 完成仪表、四端变阻器与灯泡故障。Godot 4.7.2 Stable、GDScript 静态类型、Compatibility 渲染；一单位 = 一米，+Y 向上，器材原点位于桌面。

## 模块与依赖

| 模块 | 当前责任 | 依赖与后续边界 |
| --- | --- | --- |
| Core | `EquipmentDefinition`、`EquipmentState`、`LabSession`；器材注册实例、增删、位置、方向、选择、生命周期 | 不引用 Electricity 或 Presentation，不认识电阻、电压、模型节点 |
| Presentation | `laboratory.gd` 组合入口、原生 Control、LabWorld、OrbitCamera、EquipmentView、几何辅助与展示目录 | 读 Core，几何写入 LabSession，电气写入 ElectricitySession；消费求解结果，不实现公式 |
| Electricity | CircuitData/Component、CircuitTopology、DCSolver、DenseLinearSystem、CircuitResult | 求解器仅依赖数据/数学；ElectricitySession 观察 Core 信号，不接受 Node3D、材质、相机；独立 GUT 运行。详见 ELECTRICITY.md |
| Persistence | ExperimentDocument JSON 编解码、schema_version 验证与迁移边界 | 接收/返回数据，不直接控制三维节点；失败载入不得破坏当前实验 |

主题在根 Control 的 _ready 加载并注入，所有子 Control 继承；不使用首次导入前就加载字体的全局 project theme/custom，避免新检出的工程依赖字体缓存。

没有万能 autoload。根 Control 创建 LabSession 和 ElectricitySession 并注入 LabWorld；gda 的临时 harness 只用于开发验证，验收后卸载，不进入产品工程。

## 当前核心接口

- `EquipmentDefinition extends Resource`：kind（目录键）、display_name、footprint（米）、height（米）、color。目录与电气行为分离；七种定义使用实物 GLB；Phase 3 七类均绑定电气模型。
- `EquipmentState extends RefCounted`：id（Crypto 生成 128 位、32 位 hex，创建后不变）、definition、position、yaw（弧度）。允许将来由载入器指定已有 ID。
- `LabSession.add_equipment / remove_equipment / move_equipment / rotate_equipment / select / reset` 是状态变更边界，提供 typed signal 通知视图和 UI。增删顺序保证 UI 不再持有已删除选择；删除和重置同时移除对应视图。
- `EquipmentView.setup / sync_state / set_selected / set_hovered` 只负责视觉。模型替换不更改实例 ID。
- `LabWorld.pick_equipment / table_point` 使用相机投影和独立拾取层 2；桌面网格和空间交叉无电气含义。
- `OrbitCamera.orbit / pan / zoom / reset_view` 限制距离、俯仰和焦点，避免翻转、无穷远和零距离。

桌面 1.4 × 1.2 m，最大 40 件；移动可重叠，边缘以旋转后的平面 AABB 限制。桌面 Y 固定为 0。鼠标抓取点保留偏移，经过侧栏释放后清除拖动状态。选中和悬停用不同色底板反馈。UI 面板可滚动；模型有静态碰撞盒，只用于拾取，不模拟动力学。

## 电路接口与后续边界

Phase 1 电气端子 ID 已采用稳定实例 ID + :: + 本地键，禁止 NodePath 或位置生成身份。CircuitData 导线有独立 ID、两端 terminal_id、颜色；交叉不连接，多根导线可落在同一端子。局部空间坐标由 GLB 命名锚点与 TerminalView 提供，WireView 单独维护曲线，求解模块不读取这些视觉信息。

求解入口 DCSolver.solve(CircuitData) 返回 CircuitResult：有限数值或 null（未知）及结构化诊断；拓扑与数值模型独立于渲染。四端滑动变阻器的两段电阻和金属杆节点均参与拓扑。具体单位、符号、默认参数和数值限制见 [电路接口](ELECTRICITY.md)。

未来存档最外层包含 schema_version、实验模块键、设备状态与导线端点；使用相同实例/端子 ID 恢复，不保存引擎临时 object ID。版本迁移单独测试。Phase 4已加入保存/读取与撤销工作流，详见PHASE4_ACCEPTANCE.md。

## 验证

GUT：Core 状态不变量与 Production 场景集成测试。Python `tools/verify.py`：版本、导入、Skill lint、全量编译/加载、第一方场景实例化、GUT JUnit、实际 headless boot。任何引擎 ERROR/WARNING 都会失败，不能只检查退出码。GUT 自身的 editor loader 模板有意使用占位 Resource，由框架加载流程修复，因此全依赖验证使用 load-only；所有第一方场景仍完整实例化，完整测试实际运行。

真人鼠标验收独立记录；合成输入、截图和单元测试不能作为用户验收的替代。

## Phase 2 场景适配

`ElectricitySession.bind_session` 观察 Core 增删与电池变体；Phase 2 当时只有 supply/bulb/switch/resistor 生成 CircuitComponent；Phase 3 扩展为七类。静态端子映射将实物 positive/negative、left/right 键绑定 p/n、a/b。接线柱锚点取模型命名节点，电池重建使用通配前缀兼容 1–4 节；身份始终是实例 ID + 本地键。

`connect_terminals/remove_wire/set_parameter/toggle_switch` 标记 dirty；组合入口每帧 `flush`，一次解算合并多次电气变更。移动和旋转只更新视图/曲线，不求解。器材删除由 CircuitData 清除关联导线，再同步视图。result_changed 将结果交给灯泡显示，错误/未知亮度清零，避免保留旧示数。

`LabWorld` 使用统一指针交互：点端子接线、拖底座移动、点闸刀开合、拖滑片调阻。端子拾取覆盖金属柱到旋钮的投影，普通鼠标14px/触屏24px；在器材表面按投影实际柱径收窄容差，闸刀与端子竞争时比较距离，避免吞掉底座/闸刀点击。端子固定锚点在模型局部Y=0.004 m的金属部位，与塑料帽顶分离。`WireView` 的24段、8边管状二次曲线由端点世界坐标生成，表面交叉没有接线语义；颜色仅显示。贴近或遮挡的接线柱需先放大/调整视角。

`EquipmentView` 只施加开关枢轴角度、亮度 0–1 的材质和灯光映射；额定功率与亮度计算仍在求解模块。每个灯泡有独立材质与光源。Phase 3 已接入仪表与滑动变阻器，指针和滑片消费实际电气状态。

## Phase 3 测量与故障状态

七类器材现在全部由 ElectricitySession 绑定。设置仪表 three_terminal=true 使用 low/n/high，旧二端 p/n API 保留；CircuitData 参数替换不得改变端子布局，防止导线悬空。Topology 创建两档独立理想输入支路，记录外部接线，Solver 输出 reading/range/active_port；两档同时接入显示未确定并诊断。

EquipmentView 读取 reading/range 映射指针，原始零角112°、满刻度40°是资产契约；反向/超量程仅截住机械显示，数字保留真实值。未知/错误保持零位指针并提示测量未确定。表盘特写保存/恢复 target/distance/azimuth/elevation/fov，旋转仪表时重新对准。

ElectricitySession.advance(dt) 在确定功率下积分超额电能；failure_energy 为阈值，burned 为元件状态。烧断后 Topology 不生成灯泡导电支路，Presentation 隐藏灯丝与灯光。移动、开关与降低电压不清除累计，更换才重置，删除清理；无效dt忽略，极大dt能量饱和有限阈值。这是每帧稳态求解加教学故障累计，不是瞬态电路或完整热模型。

Core 不增加电学开关/烧坏概念。Presentation 投影识别闸刀/手柄与滑片，底座拾取仍用于摆放。滑片鼠标拾取半径28px、触屏36px，按按下时缓存的导轨屏幕投影轴计算位移，不依赖掠视角射线平面求交；视觉立即跟随，参数队列只保留最新值，组合入口在每帧电路flush之前提交一次，松手/失焦补交末值。端点吸附到0/1，不改变端子身份。

触屏使用原生InputEventScreenTouch/Drag，单指复用器材指针交互，空白处旋转视角；双指按中心位移平移、距离比缩放。第二指取消单指动作意图，剩下一指不突然恢复拖动，全部松开后才开始新手势。触屏点端子/闸刀在松手时执行，系统取消触摸不执行；3D忽略Godot模拟鼠标(device=-1)，Control仍保留模拟鼠标用于按钮。根窗口转发跨面板释放并延迟兜底清理，失焦统一清理；拖动期间冻结属性栏显隐，避免viewport尺寸改变导致指针跳动。真实Windows触屏硬件不在自动化覆盖范围内。

## Phase 3 反馈改进

`assets/models/meter_scale.json` 定义表盘尺寸、印刷中心/指针轴心、零角和扫角，Blender、Pillow 和 MeterScale 共用。纹理按物理圆投影到长方形面板，避免椭圆拉伸；每档正向30格。指针目标值消费 reading/range，EquipmentView 用精确阻尼振子步进更新显示，不改变求解结果。LampBurnEffect 仅在未烧断→烧断边沿创建，短时播放本地声音及几何反馈，重复求解不重复播放，结束或换灯销毁。

非理想开关仍写入已支持的电气电阻参数；0表示理想A/电源，V的0表示无限输入电阻。ElectricitySession 记忆切回前的正电阻，删除实例同时清除。滑片拾取与拖动使用滑片顶部同一高度平面，并在UI边界吸附0/1，不给物理模型添加假小电阻。

DCSolver 可在场景外调用 LampThermal 做有界稳态电热迭代；迭代私有副本，原额定参数与 revision 不变。Presentation 只消费功率、电阻、估算温度，灯丝材质发光，不生成包围灯丝的黄色球体。电阻铭牌由运行时 TextMesh 显示当前名义参数，变阻器铭牌跟随滑片。

## Phase 4边界

ExperimentDocument通过注入Catalog resolver解码，先完整验证再经LabSession.restore_items与ElectricitySession.restore_data恢复。ClassroomTools管理文件/历史/预设，WireEndpointDrag管理长按提交/取消，CircuitMessages管理诊断文字/优先级。预设即同格式.vlab，不保存预设读数。保留未来学科模块键和未知版本拒绝机制。电路按互不连接的器材网络分区求解，故障网络不抹除其他结果。
