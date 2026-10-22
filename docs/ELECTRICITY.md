# Phase 1 电路接口与模型

用户于 2026-10-08 授权 Phase 1。新增模块全部 `extends RefCounted`，不创建/读取 Node3D、材质、相机、场景树或 UI。Core 与 Presentation 未增加电学依赖。

## 数据与依赖

`CircuitData` 持有 `CircuitComponent` 和导线；`CircuitTopology` 将器材展开为电气支路、合并理想导线；`DCSolver` 为每个导电连通岛建立 MNA，调用 `DenseLinearSystem`；`CircuitResult` 返回端子节点、相对电位、器材物理量和结构化诊断。

- 器材 ID 由调用者提供，禁止空值或 `::`，同一电路中不能重复。后续适配器应直接复用 Core 的 EquipmentState.id。
- 端子 ID 为 `instance_id::local_key`，与位置、NodePath 无关。当前端子是电气端子；三维端子的局部位置/连接类型在后续适配器提供。
- 导线独立 ID，记录 `from`、`to`、`color`；没有曲线或交叉坐标。多线同端、重复端点、自环均允许，颜色和插入顺序不影响拓扑。
- `add_component / connect_wire / remove_component / remove_wire / set_parameters` 为变更入口，更新 revision。删除器材清除全部关联导线，非法参数更新保持旧状态。
- `CircuitComponent.parameters` 构造时深复制。不要直接修改公开字段/集合；求解入口仍复查身份、数值、容量与导线，防止坏数据产生运行错误。
- `DCSolver.solve(data)` 每次从当前状态重建，新建结果，不沿用上次读数。默认容量 256 个外部端子、512 根导线，内部节点/约束总矩阵不超过 512 阶。

## 元件与单位

参数/输出内部全部使用 SI：V、A、Ω、W；滑片 position 为 0–1。未列出的参数拒绝，防止拼写错误被静默忽略。

| kind | 端子顺序 | 参数及默认值 | 模型 |
| --- | --- | --- | --- |
| source | p, n | voltage=1.5，internal_resistance=0 | 独立电压源，非零内阻通过独立内部节点串联 |
| resistor | a, b | resistance=10 | 恒定线性电阻，0Ω 使用 0V 约束 |
| lamp | a, b | resistance=10，rated_power=1.5 | 恒定电阻；功率=U·I，brightness=clamp(P/额定功率,0,1) |
| switch | a, b | closed=false，on_resistance=0 | 断开无支路，闭合使用 0V 约束或给定接触电阻 |
| ammeter | p, n | resistance=0，range=3 | 理想表为 0V 源未知电流；非理想表为给定串联电阻 |
| voltmeter | p, n | input_resistance=0，range=3 | 0 表示无限输入电阻、不加载电路；正值表示有限输入电阻 |
| rheostat | left, right, rail_left, rail_right | resistance=20，position=0.5 | 下端至滑片 R*x 与 R*(1-x)，两个上端共用金属杆 |

电压与电流均以第一端子到第二端子为正，电源供电时电流/吸收功率通常为负。仪表读数保留符号；不对接反值取绝对值。range 为所选量程，不是强行截断值，超量程仍返回实际物理值及诊断。

变阻器只有两段各自有方向的 `segments.left / segments.right` 电流和功率；四端元件没有唯一“总电流”。下端全长电阻不随滑片变化，上端两柱等电位，四端全部接入时两段都参与拓扑。精确端点 0/1 保留零电阻约束，不用很小的假电阻近似。

亮度只为后续渲染提供归一化输入，未实现真实热平衡、钨丝非线性或烧毁。额定功率不是钳制物理功率的上限。

## MNA 与数值策略

每个导电岛选一个参考节点；优先第一电源负端，否则按稳定键选择。参考值为 0 是相对电位的规范选择，不代表器材接地。岛内电位差可求，不同岛之间电位差返回 null，绝不把两个岛的人为零位相减当成电压。

- 电阻 stamp Gaa+=1/R、Gbb+=1/R、Gab-=1/R、Gba-=1/R。
- 电压约束新增支路电流未知量，KCL 加 +I/-I，约束 Va−Vb=E。理想电流表/闭合开关/0Ω 支路均用 E=0。
- 理想导线和变阻器金属杆合并节点，空间相交没有连接含义。
- 行缩放、部分主元 RREF；保存零空间。可确定的线性量返回有限数值，受自由变量影响的量返回 null，不暴露任意特解作为读数。
- 正电阻数值域 1e-9–1e12 Ω，0 另按理想约束处理；|电源电压|≤1e6 V。段电阻落在域外也拒绝，避免接近端点的下溢/巨大电导。精确 0/1 有效。
- 仪表量程数值域 1e-9–1e6（A/V），灯泡额定功率 1e-9–1e12 W，避免正数下溢或亮度计算溢出。
- 主元阈值 1e-12；归一化矛盾行 RHS 阈值 1e-9；重建原方程的残差阈值 1e-8×max(1,各项绝对值之和)。这是有限精度教学数值模型，不保证任意病态矩阵的精确秩；无法可靠求解返回 numerical_failure。
- KCL 残差（A）与总功率残差（W）同时给绝对和相对指标。非唯一支路的守恒审计使用数学特解，特解电流不进入公开测量结果。

MNA 与零电压源测流的技术依据参阅 [ngspice 官方手册](https://ngspice.sourceforge.io/docs/ngspice-manual.pdf)及 [TU Delft MNA 教程](https://analog-electronics.ewi.tudelft.nl/webbook/SED/_build/html/network_theory/NetworkTheory-1_Modified_Nodal_Analysis.html)。项目自行实现，没有引入 SPICE 运行库或外部服务。

## 结果与诊断

`status` 为 ok/warning/error。info 仅提供状态信息；warning 有可用的部分结果；error 不返回器材读数或端子电位，避免展示过期/虚构示数。成功结果中的未知量为 null，绝不输出 NaN/Infinity。

| code | 严重度 | 含义 |
| --- | --- | --- |
| source_short | error | 非零理想电源被理想导线/0V约束短接，无有限稳态解 |
| source_short_limited | warning | 含内阻电源外端短接，电流由内阻限制，仍求解 |
| conflicting_constraints | error | 理想电压约束互相矛盾，如不同电压源并联 |
| non_unique_solution | warning | 约束冗余，如相同理想电源并联；保留可确定电压/负载电流 |
| measurement_undefined | warning | 跨岛电压或不唯一仪表电流，reading=null |
| meter_reversed / meter_over_range | warning | 负向或超过所选量程的实际读数 |
| floating_island | info | 没有独立电源的导电岛，包括未接线器材 |
| switch_open / source_no_load | info | 开关断开/电源电流为零；开路按 0A 正常求解 |
| invalid_input / dangling_wire / capacity_exceeded | error | 输入拒绝，detail 包含具体原因或导线 ID |
| numerical_failure | error | 非有限中间量、病态数值或残差检查不通过 |

## 独立使用示例

```gdscript
var circuit: CircuitData = CircuitData.new()
circuit.add_component(CircuitComponent.new("battery", "source", {"voltage": 6.0}))
circuit.add_component(CircuitComponent.new("r", "resistor", {"resistance": 3.0}))
circuit.connect_wire("w1", "battery::p", "r::a")
circuit.connect_wire("w2", "r::b", "battery::n")
var result: CircuitResult = DCSolver.new().solve(circuit)
# result.component_values["r"]: voltage=6 V, current=2 A, power=12 W
```

CLI 手算示例入口 `tools/electricity_examples.gd` 输出 JSON，验证命令见 PHASE1_ACCEPTANCE.md。JSON 仅为开发输出，未添加实验存档格式或保存加载 UI。

## 阶段边界

Phase 2 已接入 EquipmentState/模型端子的适配器、三维自由接线与实时求解。Phase 3 已提供仪表与滑片实际鼠标操作；电气变更每帧自动计算，无需运行按钮。Phase 4 提供版本化实验 JSON、迁移与保存加载测试。

## Phase 2 三维适配默认值

ElectricitySession 观察 LabSession；Phase 2 当时仅电源、灯泡、开关、定值电阻绑定电气实例，Phase 3 已扩展到七类。端子映射：电源实物 positive/negative → p/n，其他 left/right → a/b。电源默认 2 节 × 1.5 V；改变节数重置到对应标称电压，也可单独设置 0–24 V。灯泡默认启用稳态温变模型，额定热态电阻 6 Ω、额定功率 1.5 W；定阻默认 10 Ω；开关默认断开。

右侧仿真参数是本阶段计算依据，改动电阻参数不重绘已制作的 10 Ω 铭牌和色环（后续应提供对应规格模型）。UI 的 I/P 按首端到末端显示；电源供电时 I/P 为负，表示电源输出能量。灯泡亮度输入由 DCSolver 的 power/rated_power 得到，Presentation 仅显示。错误或未知亮度熄灭光源，不延用旧结果。

接线、参数和删除只标记 dirty，由每帧 flush 一次计算；几何移动/旋转不改拓扑、不触发求解。仪表与四端变阻器在 Phase 1 建立独立数值测试，Phase 3 完成了三维行为。

## Phase 3 三接线柱仪表与灯泡故障

- 七类器材全部接通。three_terminal=true 的仪表使用 low/n/high，低/高档 A:0.6/3、V:3/15，旧二端 p/n 和 range 参数保留。已有实例不能切换端子布局，应删除后重建。
- 两输入共用负柱的理想仪表：A是两个独立0 V支路，V默认无限输入电阻（可选有限 input_resistance）。负柱和唯一量程柱接线完整才读对应支路电流/电位差；同时接两档产生 meter_multiple_ranges，不虚构合并示数。
- reading 保留有符号真实值，range/active_port 表示量程；机械针截在边界，未知隐藏。支持 meter_reversed、meter_over_range、measurement_undefined，未模拟真实分流器表头及接两档造成的损伤。
- lamp 新增 burned:bool、failure_energy:J（默认3 J，必须有限正值）。烧断无电导，I/P/brightness=0，端子不变，电压仍可测。
- E_excess=∫max(P−P_rated,0)dt，无冷却；累计达到阈值烧断。3 V /6 Ω是1.5 W，长期不积累；6 V /6 Ω是6 W，超额4.5 W，约2/3 s达3 J。降低电压不能修复，更换才恢复。
- 这是课堂过载/断路展示的显式教学参数，不预测材料热传导、烧断温度或真实寿命。仪表超量程仅提示，不烧表。

## Phase 3 可选非理想模型

三种器材默认仍理想。取消UI中的理想勾选后：电源组默认总内阻0.5 Ω（不是每节内阻），电流表默认串联0.1 Ω，电压表默认输入3000 Ω。这些是可编辑教学参数，不能当成商品标称值；两量程使用同一个设置的输入电阻，未建模真实分流器/倍增电阻网络。电源参数voltage为电动势，输出voltage为端电压；两者在带负载和内阻时不同。理想V的input_resistance=0是无限输入阻抗的约定，不是短路。

验证6 V电动势、2 Ω源内阻、1 Ω A内阻、10 Ω定阻和10 Ω V跨定阻：等效负载5 Ω，总阻8 Ω，A=0.75 A，V=3.75 V，V电流=0.375 A，电源端电压4.5 V；两量程均按同一真值、KCL与功率平衡验证。内阻2 Ω电源外端短路为3 A，理想源短路仍拒绝。


## 灯泡稳态电热近似（v0.3.4）

产品新建灯泡 `temperature_dependent=true`，可关闭恢复恒阻；底层旧数据未指定该字段时保留恒阻兼容行为。名义 resistance 表示额定热态阻值，不在迭代中修改用户参数。LampThermal 与 DCSolver 不依赖场景。

设环境 Ta=293.15 K、额定 Tr=2700 K、冷热阻比10，采用额定点归一化的辐射散热 P/Pr=(T⁴−Ta⁴)/(Tr⁴−Ta⁴) 和正温度系数线性电阻 R(T)=Rnom/10×[1+9(T−Ta)/(Tr−Ta)]。每次 MNA 求得功率后松弛40%更新电阻，最多160次，相对阻值误差≤1e−9；超过数值域或不收敛明确返回错误，不保留旧解。无可确定功率的支路不伪造温度。

额定3 V/6 Ω/1.5 W时得到0.5 A、2700 K；1.5 V时独立标量求根得到0.3306693792 A；零电压时冷阻0.6 Ω。测试同时检查KCL、功率守恒、串并联、多灯泡和用户参数不变性。

钨电阻随温度上升的定性依据见 [NIST 推荐电阻率资料](https://srd.nist.gov/JPCRD/jpcrd258.pdf)。上述数值为课堂演示参数，没有使用该文献拟合真实灯泡；不包含对流、热容量、开灯冲击电流或精确寿命。右栏温度明确为估算稳态值。原超额电能烧断模型独立保留。

## 2026-10-10：器材故障补充

source/ammeter/voltmeter/galvanometer支持failed:bool，失效后端子不变、内部开路，表的reading=null且保留实际接线量程元数据。新增equipment_failed及meter_short_hazard诊断；理想表直接完成电源短路时只报告拓扑风险，不生成无限电流。ElectricitySession使用独立EquipmentFailure累积教学风险并提供replace_equipment，阈值、冷却、表现与限制见[PERFORMANCE_AND_FAULTS.md](PERFORMANCE_AND_FAULTS.md)。本补充替代上文“仪表仅提示、不烧表”的旧阶段说明。

## Phase 4补充
DCSolver按互不连接的器材网络分别求解并合并结果。局部短路或约束冲突仍诊断error，同时保留其他网络的确定量；同一多端器材仍作为一个原子关联网络。LED支持failed，故障开路；正向超过1.5倍额定电流按(ratio−1.5)/s累计，反向超过5V按(|U|−5)/5 /s累计，上限4/s，解除后15%/s冷却；这是教学损坏近似。保存实验保留电气参数和累计值，但结果重新解算。端点改接经CircuitData.reconnect_wire验证后原子替换，导线ID/颜色/另一端不变。

## v0.5.0扩展

学生电源复用source，增加student/ac/enabled布尔参数。student=true时DC限0–24 V、AC限0–220 V，关闭输出为开路。bell端子为coil_a/coil_b/contact_a/contact_b，resistance默认30 Ω；contact_closed由独立BellMechanism驱动。PeriodicSolver按网络隔离，交流32相位采样；直流接口仍保留。串联源短路通过SourceLoopFaults检查无负载源回路，并给每个受影响电源诊断，不虚构理想短路电流。详细限制见STUDENT_SOURCE_AND_BELL.md。
