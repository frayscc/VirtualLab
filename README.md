# VirtualLab

面向中国初中课堂的离线三维物理实验室。当前完成 **Phase 0 交互与实物参考模型、Phase 1 独立直流电路求解模块**。三维实验台尚未接入电路计算；自由接线与实验存档在后续阶段实现。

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

Phase 0 工程可启动；Windows 独立便携导出与实机验收尚未进行，安排在 Phase 5。

## 操作

左侧点击添加七类实物参考器材；中央左键选择/拖动；右键拖动旋转视角；中键拖动平移；滚轮缩放（亦支持触控板手势）。R 旋转器材 15°，Delete/Backspace 删除，Esc 取消选择。右侧显示位置、角度、尺寸及稳定实例 ID；顶部恢复视角或确认清空。选中后点击右侧“近看器材”检查模型与刻度。

电源支持 1–4 节串联：左侧设置新电源节数，选中已有电源后可在右侧修改节数。外形、拾取范围及桌面边界同步更新。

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
- [电路接口、模型与诊断](docs/ELECTRICITY.md)
- [实物模型验收、高清贴图与重建](docs/PRODUCT_MODEL_ACCEPTANCE.md)
- [第三方来源与许可证](THIRD_PARTY.md)
