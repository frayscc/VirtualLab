# VirtualLab

面向中国初中课堂的离线三维物理实验室。当前完成 **Phase 3 高级电学器材**：七类器材可自由接线、求解、测量，支持双量程仪表与指针惯性、表盘特写、四端滑动变阻器、灯泡过载反馈和可选非理想模型。存档、课堂预设与撤销留待 Phase 4。

## 启动

使用 **Godot 4.7.2 Stable** 导入根目录 `project.godot`，按 F6/F5 运行。无需联网下载运行时资源。

本机 macOS 已安装引擎：

```sh
GODOT_BIN="$HOME/.local/share/virtuallab/Godot.app/Contents/MacOS/Godot" ./tools/run.sh
```

Windows 使用官网下载的 4.7.2 标准版（非 .NET 版），可从项目管理器导入，也可在 PowerShell：

```powershell
& 'C:\Tools\Godot_v4.7.2-stable_win64.exe' --path 'C:\Projects\VirtualLab'
```

Windows 便携版从 [GitHub Releases](https://github.com/frayscc/VirtualLab/releases) 下载最新 Windows x64 ZIP，解压后双击 `VirtualLab.exe`，无需安装引擎。仓库为私有，需要有仓库访问权限。构建与验证说明见 [Windows 发布说明](docs/WINDOWS_RELEASE.md)。Windows GUI 与核显性能仍需实机验收。

默认 1600×900（16:9），F11 全屏，Tab 收起两侧面板；属性栏仅在选中时展开。按窗口实际像素渲染，4K 屏幕设置为 3840×2160 后全屏使用原生分辨率；顶部显示三维操作区实际尺寸，不以低分辨率画面拉伸。桌面为 1.4×1.2 m。表盘两档共用刻度线、保留两行数字。

## 操作

左侧点击添加七类实物参考器材；中央左键选择/拖动；右键拖动旋转视角；中键拖动平移；滚轮缩放（亦支持触控板手势）。R 旋转器材 15°，Delete/Backspace 删除，Esc 取消选择。右侧显示位置、角度、尺寸及电气参数；顶部恢复视角或确认清空。选中后点击右侧“近看器材”检查模型与刻度。

电源支持 1–4 节串联：左侧设置新电源节数，选中已有电源后可在右侧修改节数。外形、拾取范围及桌面边界同步更新；切换节数后电压按每节 1.5 V 更新，端子身份与连接保留。

点击顶部“接线模式”或按 W：依次点击两个接线柱连接，支持同一柱接多根线；Esc 取消正在连接的导线。可选红、黑、蓝线，颜色只影响外观。接线模式点击导线，再按 Delete 或右侧按钮移除。切回摆放模式后可移动/旋转器材，导线自动跟随。

开关默认断开；摆放模式单击铜闸刀或黑色手柄、选中后按空格，或使用右侧按钮闭合/断开。选中电源、灯泡或电阻，在右侧调整 V/Ω 并查看有方向的 U/I/P；灯泡按恒阻模型的功率更新亮度。电源短路会提示并熄灭灯泡，移除短接后自动恢复。

新电源默认 2 节 / 3 V；灯泡默认 6 Ω、额定 1.5 W；定值电阻默认 10 Ω。尚未支持灯泡旋拧拆卸、导线拖动改接或真实灯丝热模型。

电流表接线柱为 −、0.6 A、3 A，电压表为 −、3 V、15 V：接哪一个量程柱就读哪一档，不要同时接两档。选择仪表后点击“表盘读数特写”，Esc / 返回按钮恢复原视角。

表盘每档正向满量程均为30格：电流表3 A档每格0.1 A、0.6 A档每格0.02 A；电压表3 V档每格0.1 V、15 V档每格0.5 V。指针有衰减晃动，稳定后指向实际读数。

电源和电表默认勾选“理想”；取消后设置电源组总内阻、电流表串联内阻、电压表输入电阻，切回理想后保留上次设置。

变阻器 A/B 为电阻丝两端，C/D 为同一滑杆的两端。直接拖动滑片或使用右侧滑条；A/B 全长阻值不随滑片改变，A/C、B/C 随滑片变化。拖动两端会吸附，也可点击到左/右端按钮精确到0/1；两段阻值同步显示。

灯泡累计超额电能达到 3 J 后烧断为开路。默认额定功率 1.5 W，累计 max(P−额定功率,0)×时间；降低电压不能修复，先降压再点击“更换烧坏的灯泡”。烧断有短促音效、闪光、火星、烟雾及文字提示。这是教学近似，不预测实物寿命。

## 自动验证

Python >=3.10，Godot 4.7.2；GUT 9.7.1 已随仓库提供：

```sh
python3 tools/verify.py --godot /path/to/Godot
```

Windows：`py tools/verify.py --godot C:\Tools\Godot_v4.7.2-stable_win64.exe`。

验证器执行真实引擎导入、加载/解析、第一方场景实例化、GUT、启动检查。日志和 JUnit 在 `artifacts/`（不提交）。GitHub Actions 配置执行同一入口，需将仓库推送到 GitHub 后才会运行。

- [架构](docs/ARCHITECTURE.md)
- [工具链与项目 Skills 规划](docs/TOOLCHAIN.md)
- [阶段验收与实际结果](docs/PHASE0_ACCEPTANCE.md)
- [Phase 1 电路验收与运行命令](docs/PHASE1_ACCEPTANCE.md)
- [Phase 2 操作与人工验收](docs/PHASE2_ACCEPTANCE.md)
- [Phase 3 仪表、滑片与烧坏验收](docs/PHASE3_ACCEPTANCE.md)
- [Phase 3 刻度、端点与非理想模型改进验收](docs/PHASE3_REFINEMENTS.md)
- [电路接口、模型与诊断](docs/ELECTRICITY.md)
- [实物模型验收、高清贴图与重建](docs/PRODUCT_MODEL_ACCEPTANCE.md)
- [第三方来源与许可证](THIRD_PARTY.md)
