# Windows 便携构建与发布

用户明确授权发布已验收 Phase 3 的 Windows 试用版；`v0.3.6`新增灵敏电流计、双掷、LED和扇叶电动机，改进字号/默认隐藏参考读数/指针晃动及原创启动画面，保留可关闭的灯泡稳态温变近似；保留统一交互、触屏和原生分辨率布局。未实现 Phase 4；不代表 Phase 5 的完整课堂和性能验收完成。真实Windows鼠标/触屏操作检查见 INTERACTION_ACCEPTANCE.md。

使用 Godot 4.7.2 标准版与同版本官方导出模板。可在 macOS 交叉导出 Windows x64；本机不能原生运行 Windows EXE。Python 3.11+ 用于校验、打包。模板下载仅发生在开发/CI，产品运行完全离线。

```sh
python3 tools/install_export_templates.py --archive /path/to/cache/export_templates.tpz
python3 tools/verify.py --godot /path/to/Godot
python3 tools/export_windows.py --godot /path/to/Godot \
  --output /path/outside/project/windows --source-revision "$(git rev-parse HEAD)"
```

输出必须在项目目录外，防止旧构建被重新打包。发布应从干净提交构建。本机存在未提交修改时，可 `git archive HEAD` 提取到临时目录再运行上述命令。

导出预设 `Windows x64 Portable` 使用 Compatibility、x86_64、release 模板、嵌入 PCK；关闭资源图标修改，无需 Wine/rcedit。EXE外壳保留默认引擎图标，启动画面/窗口图标使用原创VirtualLab，未做代码签名。显式包含表盘 JSON，排除测试、建模脚本和参考照片。ZIP 包含 EXE、中文说明、构建信息及引擎/字体许可证；旁附 `SHA256SUMS.txt`。

`Windows portable build` workflow 可手动触发：先校验官方引擎和模板，再执行完整工程验证、导出和原生 Windows EXE 无界面启动，保留便携包和日志。另用同版本 Windows 编辑器直接读取 EXE 的嵌入包进行集成检查：创建全部十四个模型（包括四种电池节数）、十一类器材、表盘 JSON 和声音，以 3 V / 10 Ω 回路断言电流表 0.3 A、电压表 3 V，并检查开发目录没有混入产品。官方 release 模板禁用 `--path` 与外部 `--script`，原生启动不传这些参数。

发布流程：从指定提交运行 workflow，下载成功构建的 `VirtualLab-windows-x64` artifact，核对 SHA256，再创建同提交的版本标签，上传 EXE、ZIP 和 SHA256 文件到 GitHub prerelease。不上传到 Git 源代码历史。私有仓库 Release 需相应访问权限。

也可手动运行 `Publish verified Windows release`，填写成功的 Windows build run ID 与既有标签。该工作流在 GitHub 内下载构建产物，核对 build 成功、workflow 名称、标签提交、SHA256、包内 EXE 一致性和原生验证标记后才发布，避免本机网络下载速度影响上传。它不会重新编译或替换已经测试过的包。

Windows 人工验收：断网解压 ZIP 并启动，检查中文文字和模型；按包内说明搭建 3 V / 10 Ω 测量；操作接线、表盘特写、闸刀、滑片两端、烧灯和换灯；确认声画、缩放、拖动、窗口调整。记录 Windows 版本、显卡、分辨率和帧率。自动 headless 检查不能代替这些步骤。

## v0.4.0资源分离
export_presets.cfg关闭embed_pck，产物为VirtualLab.exe及同目录VirtualLab.pck。发布只推荐完整ZIP；独立EXE下载必须配同版PCK。构建脚本将PCK写入ZIP并同时生成EXE/PCK/ZIP的SHA256；发布流水线核对三者哈希和包内文件一致性。脚本、模型和字体仍在一个资源包中，尚无逐模型热更新。Phase4保存/改线与验收见PHASE4_ACCEPTANCE.md。
