# 第三方资源与工具

全部运行资产在仓库中，不通过 CDN 或运行时下载。实验台、主题及七类实物参考器材模型均为本项目原创内容；模型没有抽取教材图片或外部纹理。

| 内容 | 固定版本 / 来源 | 许可证与范围 |
| --- | --- | --- |
| Godot Skill | https://github.com/haxqer/godot-skill ，`skill/godot/`（安装日 2026-10-08；源码 commit 见 docs/TOOLCHAIN.md） | MIT，`.agents/skills/godot/LICENSE`；仅开发工具，`.gdignore` 隔离 |
| GUT | https://github.com/bitwes/Gut/releases/tag/v9.7.1 | MIT，`addons/gut/LICENSE.md`；vendored addon 未修改；其字体许可证随 fonts 目录保留 |
| Noto Sans SC variable font | https://github.com/google/fonts/tree/main/ofl/notosanssc | SIL OFL 1.1，`assets/fonts/OFL.txt`；中文字体随离线产品提供，不依赖系统字体 |
| Godot 4.7.2 | https://github.com/godotengine/godot/releases/tag/4.7.2-stable | MIT；引擎安装在仓库外，发行时保留官方引擎版权及组件声明 |
| gda 0.23.0 | https://github.com/aigengame/godot-agent | MIT；仅 `.tools` 隔离开发环境，不进入运行时；包依赖固定快照见 tools/gda-requirements.txt |
| Blender 5.2.2 LTS | https://www.blender.org/ | GPL；本机现有外部建模工具；追加模型工作通过自编 Python 生成 GLB 与可编辑 .blend，字母/数字以内置 Bfont 转换网格，不复制外部字体文件 |

Blender MCP 本阶段未安装、未引用代码或第三方素材；配置评估链接与后续流程在 docs/TOOLCHAIN.md。未来模型、材质、纹理、声音应分别登记实际来源和许可，禁止把工具自身开源许可当成生成素材的许可。

用户提供教材摘页 1.pdf / 2.pdf / 3.pdf 仅用于内部外观参考，权利信息未提供；原文件保持在根目录并忽略提交，不随产品分发。图号与建模约束见 docs/EQUIPMENT_REFERENCES.md。

Pillow 11.3.0（https://pypi.org/project/pillow/11.3.0/ ，MIT-CMU）仅用于自编高清纹理生成脚本，固定在 tools/model-requirements.txt，未 vendored 库代码，不进入运行时。生成贴图使用项目已有 Noto Sans SC（OFL）与原创绘制。

用户提供的十六张商家商品图仅内部建模参考，来源 hash 在 docs/product_reference_manifest.json；原图保存在忽略且 .gdignore 隔离的 references/product_photos，不进入 Git 或发行包。产品贴图均重绘。

PyYAML 6.0.3（https://pypi.org/project/PyYAML/6.0.3/ ，MIT）仅用于 Skill Creator 的项目 Skill 校验，在 tools/skill-requirements.txt 固定；安装于忽略的开发 venv，不进入运行时或 CI 求解依赖。

烧灯音效 `assets/audio/lamp_burn.wav` 为本项目合成的原创声音，没有使用商家录音或采样库。使用已登记 MIT Godot Skill 的 `scripts/assets/make_sfx.py`，hit preset、seed=47、duration=0.26 s、peak=-5 dBFS；运行时仅使用本地 PCM WAV。重新生成命令见 Phase 3 改进验收文档。火星、闪光、烟雾均由原创 Godot 几何与材质生成。

Windows 便携包使用官方 4.7.2-stable Windows x64 release template，压缩包 SHA256 固定于 `tools/install_export_templates.py`。`licenses/Godot-LICENSE.txt` 和 `Godot-COPYRIGHT.txt` 原样取自官方 `4.7.2-stable` 标签；与字体 OFL 一起放入便携 ZIP。GUT、Skill、Blender 源文件、测试及用户参考照片均不随 EXE 分发。

0.3.6新增G/SPDT/LED/电动机GLB、G表盘2K贴图与VirtualLab启动/窗口图标均由本项目Python/Blender原创构造，未复制商品照片像素。用户本次提供四张实物照片仅内部参考。只读评估外部UI Skills，未复制其代码/安装运行工具，链接见docs/EXTENDED_DEVICES.md。

本项目新增 battery_fault.wav / meter_fault.wav 由 tools/build_fault_audio.py 原创确定性合成；不包含第三方录音或商品图纹理。

v0.5.0学生电源、电铃及其哑光材质由tools/build_equipment.py原创生成。用户两张商品照片仅为内部外形参考，未复制图片或作为纹理发行；用户明确追加的四接线柱优先于商品图。bell_strike.wav由tools/build_bell_audio.py原创加法模态合成（44.1 kHz、16-bit mono、0.5秒），无第三方录音。
