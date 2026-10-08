# Phase 0 验收报告（2026-10-08）

开发完成，等待用户课堂验收。没有进入 Phase 1。

## 交付

- Godot 4.7.2 Compatibility 工程、中文原生 Control UI 和离线中文字体。
- 1.8 × 1.0 m 三维桌面、相机轨道/平移/缩放、七类独立几何占位视图。
- 添加、悬停、选中、保留抓取偏移拖动、边界约束、旋转、删除、确认重置；实例 ID 不随交互变化。
- 分层 Core / Presentation，Electricity / Persistence 的后续边界；GUT、统一验证命令、CI、AGENTS、变更与许可证记录。
- 用户追加的三个 PDF 已视觉审查并纳入后续建模规范，不将其教材页面提交或分发。

## 实际执行结果

平台：macOS，Apple M4；引擎 `4.7.2.stable.official.ed1daf0bf`；Compatibility OpenGL；Blender CLI `5.2.2 LTS`。

`/opt/homebrew/bin/python3 tools/verify.py --godot /Users/fray/.local/share/virtuallab/Godot.app/Contents/MacOS/Godot`：

| 检查 | 结果 |
| --- | --- |
| 实际版本与 editor import | 通过，无 ERROR/WARNING |
| Skill lint | 通过，0 错误、0 警告 |
| 全依赖编译/加载 | 通过，0 错误、0 警告 |
| 第一方生产场景完整实例化 / 节点配置 | 通过，0 错误、0 警告 |
| GUT 9.7.1 | 14/14，115 断言，无失败、跳过或弃用提示 |
| 真实 headless boot，120 帧 | 通过，无 ERROR/WARNING |
| gda script validate | 当前脚本与 GUT 均 valid；工具/示例目录用 .gdignore 隔离 |
| gda windowed wait-ready / diag errors | clean_start=true；无运行错误 |
| gda 输入验证 | 右键序列使 azimuth 从 0.35 变为 -0.29；中键使 target 从 0 改变 |
| 可见 GUI 交互（计算机操作工具，非真人课堂验收） | 实际点击添加、选中、鼠标拖动、R 旋转、Delete 删除、滚轮缩放；属性与位置同步。1280×800 和独立启动的 1024×640 窗口视觉检查通过 |

干净 Git 快照的首次验证发现全局主题在字体首次导入前加载会产生错误；已改成运行时加载主题并在根 Control 注入，避免解析阶段预加载字体。修复后将 Git 快照解包到全新目录，从零导入且不依赖 .godot/.tools 缓存，所有检查再次通过：14/14 测试、115 断言、无引擎 ERROR/WARNING。官方 macOS 下载包 SHA-512 已与官方 SHA512-SUMS.txt 核对一致；CI 同样校验 Linux 包。

日志、JUnit 和开发截图在本机 `artifacts/`，不提交缓存。CI 配置已写入，尚无 GitHub 远程与 CI 实际运行结果。

GUT 的 `addons/gut/gut_loader_the_scene.tscn` 是带占位 Resource 的 editor loader 模板，直接实例化会产生脚本赋值错误；框架自己的 loader 会处理它。故全第三方资源验证使用 load-only，所有第一方场景仍完整实例化，且 GUT 实际执行。这不是隐藏生产场景错误。

gda 直接运行中修改 macOS 根 Window.size 后，本机捕获到未刷新/空白帧（render_frame 不推进）；没有把该截图当成视觉通过。改为用真实 Godot CLI `--resolution 1024x640` 启动，使用原生窗口截图确认布局。后续截图自动化须检查 receipt 的 render_frame 与非空内容。

## 用户人工验收（待执行）

1. 用 Godot 4.7.2 导入 project.godot，F5 启动；初始桌面为空、中文正常。
2. 从器材库逐一添加七类器材；计数正确、实例 ID 各不相同、选中提示与属性对应。
3. 在不同视角点击/拖动器材；保持抓取点、不跳位，拖到桌边后完整底座留在桌面；拖出视口到侧栏释放后不会继续粘着鼠标。
4. R 或右侧按钮旋转 15°；边缘旋转仍约束在桌面。Delete/Backspace 删除选中项；Esc 取消选中；删除不存在选择不会出错。
5. 右键拖动旋转视角，中键拖动平移，滚轮缩放；极限位置不会翻转或穿过器材。顶部恢复视角复位。
6. 清空实验台先弹确认；取消保留器材，确认清空；随后可再次添加。
7. 缩至 1024×640，放大窗口；器材库、属性、中央视口和顶部/底部提示不重叠、能操作，侧栏必要时可滚动。
8. 添加至 40 件，第 41 次给出上限提示；重复增删/清空 10 次，界面保持响应。
9. 使用 Windows 4.7.2 编辑器运行同一工程做交互复验。本阶段未执行该实机项。正式 Windows 离线便携导出和核显性能验收安排在 Phase 5。

## 未实现与已知限制

电路求解、端子接线/导线、开关电气行为、滑片操作、仪表示数、功率发光、存档、课堂预设、撤销重做、精细 GLB、Windows 便携包均不属于 Phase 0。当前模型尺寸仅为合理占位尺寸，未经实物测量；允许器材重叠，尚无碰撞避让。40 件上限服务于交互稳定性，非性能基准。关闭程序会丢失桌面状态。

由用户按上述步骤验收后再授权 Phase 1。
