# 教材参考器材模型验收（用户追加范围）

2026-10-08 用户要求优先实现根目录 1.pdf / 2.pdf / 3.pdf 中的器材外观，因此提前完成模型工作；没有推进 Phase 1 求解器。参考图号、hash 与来源限制见 EQUIPMENT_REFERENCES.md。该报告补充而不覆盖 Phase 0 的历史验收记录。

## 交付与结构

七个独立 `assets/models/*.glb`，已替换实验台占位器材。支持原有选择、拖动、旋转、删除及新增“近看器材”。

| 器材 | 宽 × 深 × 高（cm） | 主要参考细节 |
| --- | --- | --- |
| 直流电源 | 23.5 × 8.5 × 6.7 | 两节金黄色干电池、灰蓝电池座、极性标记 |
| 灯泡 | 13.5 × 8.5 × 13.5 | 透明玻璃壳、灯丝、螺口、陶瓷环、圆柱灯座和两红柱 |
| 开关 | 17 × 9.5 × 12.5 | 灰蓝底座、金属刀片、浅色绝缘柄、独立铰链 |
| 定值电阻 | 16.5 × 7.4 × 7.4 | 棕铜色线绕筒、金属端支架 |
| 滑动变阻器 | 25 × 13 × 13 | 线绕筒、金属滑杆、浅色柄、四个端子和独立滑片 |
| 电流表 | 18 × 15 × 21.4 | 白色双标尺 0–0.6 / 0–3 A，灰蓝壳、绿色面板、公共端及两红量程端 |
| 电压表 | 18 × 15 × 21.4 | 白色双标尺 0–3 / 0–15 V，其余结构与电流表一致 |

尺寸为原型设计值，尚未通过实物测量；不将插图透视比例当成实测尺寸。GLB 为米制、Godot +Y 向上、桌面原点。材质使用金属度/粗糙度区分塑料、金属、陶瓷、玻璃；Compatibility 使用透明玻璃近似与 4× MSAA，无外部纹理。

`manifest.json` 记录占地、高度、端子在 Godot 坐标中的连接位置、三角形数、网格数及活动部件名称。`{kind}__Terminal_{key}` 保留稳定本地端子键，滑动变阻器为 `coil_left/coil_right/rail_left/rail_right`；仪表为 `common/low/high`。后续自由接线使用实例 ID + 本地键，不把 NodePath 当作持久身份。

刀闸 `switch__KnifePivot`、滑片 `rheostat__Slider`、仪表 `{kind}__NeedlePivot` 可独立控制。目前指针在零位、刀闸呈断开、滑片在中间，仅有模型节点；没有闭合开关/滑动调阻、连接线、读数和亮度的电气行为。

## 重建与查看

运行工程不需要 Blender。修改模型时使用本次实际验证的 Blender 5.2.2 LTS：

```sh
blender --background --python-exit-code 1 --python tools/build_equipment.py
python3 tools/verify.py --godot /path/to/Godot-4.7.2
```

重建命令覆盖七个 GLB、manifest 以及 `tools/model_sources/equipment_library.blend`；该可编辑源保留分组、材质、端子及枢轴，`.gdignore` 避免 Godot 自动调用 Blender 导入。运行资源直接使用已提交的 GLB。

使用真实可见 Godot 窗口输出模型检查图（不能使用无渲染的 headless 替代）：

```sh
/path/to/Godot --path . --script tools/model_preview.gd -- --capture=/absolute/path/gallery.png
/path/to/Godot --path . --script tools/model_preview.gd -- --kind=rheostat --view=back --capture=/absolute/path/detail.png
```

可选 kind 为七种目录键，view 为 front/side/back/top。工具等待实际渲染后保存截图并退出。截图工具为开发用途，不进入课堂操作流程。

## 实际验证结果

本机 macOS / Apple M4；Godot 4.7.2 Stable Compatibility，Blender 5.2.2 LTS。

- Blender Python 实际执行并导出七个 GLB 与 .blend。
- Godot 编辑器导入、静态 lint、引擎资源加载/解析、生产场景实例化、120 帧 headless 启动通过，没有引擎 ERROR/WARNING。
- GUT 实际执行 **19/19 测试、233/233 断言**。新增五项资产测试覆盖七种模型的非空网格/包围范围/桌面高度，仪表端子、四端变阻器、活动节点、网格共享及端子坐标一致性。
- 实际窗口渲染检查全套器材、电流表正面、变阻器背面和灯泡侧面；玻璃内灯丝、仪表双刻度、线绕筒及滑杆可见。
- 真实鼠标实测电压表添加、近看、拖动，键盘 R 旋转至 15°，属性与模型同步，删除后计数恢复且选择清空。
- 从 Git 提交导出的无 `.godot` 缓存副本重新执行完整验证，首次导入、19 项测试及启动检查均通过。
- 同一验证入口已在 GitHub Actions；本次未推送或执行远端 CI，未验证 Windows 与核显设备性能。

本机日志与截图保存在忽略的 `artifacts/`。窗口运行须另查其日志，自动测试不能代替真人课堂验收。

## 用户人工验收步骤

1. Godot 4.7.2 导入根目录 `project.godot` 并运行，左侧依次添加七类器材。
2. 对照三个 PDF，确认金黄色电池、灰蓝底座、刀闸与灯座、棕金绕线筒，以及仪表灰蓝外壳/绿色接线面板的外观。
3. 选中仪表点击“近看器材”，核对 A/V、双量程刻度和三个接线柱；转动视角检查外壳侧面。
4. 近看滑动变阻器并改变视角，确认四个接线柱和独立滑片结构；近看灯泡检查灯丝、玻璃与螺口。
5. 拖动、R/属性按钮旋转、删除，确认模型与选择框/属性同步，桌面边界有效。
6. 反馈外形和尺寸比例需要调整的位置。本次不验收通电、接线、仪表测量或滑片调阻；这些仍属于后续功能。

尚存限制：没有照片级玻璃折射/反射、线绕与刻度采用便于维护的几何近似，遮挡处结构为原型设计，需实物与教学人员复核；模型间允许重叠（继承 Phase 0 放置逻辑）。Windows 实机和最终视觉/性能验收仍待相应阶段。
