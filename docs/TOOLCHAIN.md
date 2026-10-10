# Phase 0 工具链检查（2026-10-08）

正式开发前检查记录：初始工作区为空，无 Git 仓库和 Godot 工程。

| 工具 | 实际状态 / 责任 | 本阶段决策 |
| --- | --- | --- |
| Godot | 官方 4.7.2 Stable macOS universal，CLI 返回 `4.7.2.stable.official.ed1daf0bf` | 已安装至 `~/.local/share/virtuallab/Godot.app`；解析、运行、测试用它 |
| Blender | PATH `/opt/homebrew/bin/blender`，实际 `5.2.2 LTS` | 已可用，Phase 0 不制作精细模型 |
| Godot Skill | `.agents/skills/godot/SKILL.md` 已安装并阅读；上游声明验证于 4.7，支持 4.x | 本轮手工读取后启用；Codex 下一轮可自动发现，使用其 lint/validate/runtime 工作流 |
| Skill Installer / Creator | 内置 Skills 已读取 | 前者安装项目 Skill，后者规划三个阶段性项目 Skill |
| Python | 系统 3.9.6；进一步检查发现 Homebrew 3.14.7 | Skill 工具使用 Homebrew Python |
| gda | 初始未安装；已审核上游 `pyproject.toml`：0.23.0，Python >=3.13，pydantic/typer；macOS Live 要 Godot >=4.6 | 隔离 `.tools/gda-venv` 安装 PyPI wheel 0.23.0，不运行远程安装脚本；使用 CLI，不改全局 MCP 配置 |
| GUT | 初始未安装；上游版本矩阵明确 9.7.1 对应 4.7.x | 固定 9.7.1，离线 vendor `addons/gut`，实际测试后再判断兼容性 |
| MCP | 当前暴露的工具中没有 Godot / Blender MCP | 不声称已连接；gda CLI 足够，Blender MCP 留到 Phase 2 |
| Git / gh | 可执行 | 初始化 Git 并本地提交；没有远程仓库，CI 先提交配置 |
| Windows / export templates | 当前 macOS，无 Windows 验收机器；本阶段未安装导出模板 | Windows 便携发布属于 Phase 5，不提前宣称完成 |

Godot Skill 与 gda 在场景编辑、脚本检查、运行、截图、输入和导出方面重叠。前者提供工作流程及备用脚本，gda 提供结构化 CLI 与可选 MCP。GUT 负责断言行为，不能用工具安装或引擎启动代替功能验证。Blender 负责模型生产，与 Godot 的物理和课堂交互职责不同。

来源：[Godot release](https://github.com/godotengine/godot/releases/tag/4.7.2-stable)、[Godot Skill](https://github.com/haxqer/godot-skill)、[gda](https://github.com/aigengame/godot-agent)、[GUT 版本表](https://github.com/bitwes/Gut#installation)。

## gda 再安装

有 Python 3.13+ 时：`python3 -m venv .tools/gda-venv`，然后 `.tools/gda-venv/bin/python -m pip install --only-binary=:all: gda==0.23.0`。
设置 `GDA_GODOT` 为实际 Godot 路径、`GDA_PROJECT` 为工程根目录。`gda info --json` 验证引擎。Live daemon 仅开发使用，不得成为离线产品依赖。依赖列表记录于 `tools/gda-requirements.txt`。

## Blender MCP 后续手动流程（尚未执行）

上游：[mcp-for-blender](https://github.com/ahujasid/mcp-for-blender)。后续先固定 release / 提交并审核 addon 与包依赖，再使用官方 uv（macOS `brew install uv`），执行 `uvx mcp-for-blender install-addon`；在 Blender Preferences 启用 Interface: MCP for Blender。通过 `codex mcp add blender -- uvx mcp-for-blender` 注册 stdio 服务，重启客户端，在 Blender 的 N 面板启动服务。上游连接默认 localhost:9876；socket 无认证，保持本机，按操作需求评估 SAFE_MODE。导出 GLB 后必须检查米制尺寸、轴向、接线柱命名和活动部件层级，并视觉验收。Phase 0 不运行一键安装脚本，不启用在线素材或生成服务。

## 项目 Skills 规划（遵循 Skill Creator）

此时建立规范，不发布空壳 Skill。对应阶段从实际任务提炼、初始化 `SKILL.md`、添加必要参考与验证器，然后用 Creator 的 `quick_validate.py` 检查并用真实任务验收。

- Phase 1 `physics-validation` 已创建于 `.agents/skills/physics-validation/`，按 Skill Creator 初始化、实装并通过 quick_validate.py：SI 单位、理想模型、解析真值、绝对/相对误差与异常电路；求解器测试不依赖 Node3D。校验器使用开发 venv 的 PyYAML 6.0.3，不进入课堂运行依赖。
- Phase 2 `equipment-modeling`：米制真实比例，+Y 向上，原点落在桌面，稳定接线柱键与局部坐标，PBR、活动部件层级、GLB 导入和多视角尺寸验收。
- Phase 0/4/5 `godot-classroom-qa`：当前规范见 PHASE0_ACCEPTANCE.md；之后提炼鼠标操作、仪表可读性、性能、Windows 无网验收。不要以单元测试或合成输入取代真人操作。

Godot Skill 安装来源提交：`037c03e9858ae748bf66c010aeb9942dbe9b93d6`（GitHub main，Installer archive）。

引擎官方 macOS 安装 ZIP 已与该 release 的 SHA512-SUMS.txt 比对一致；本阶段验证结束已 stop/uninstall gda harness，仅保留隔离 CLI 环境。

2026-10-10：按用户要求联网检索并只读评估Godot UI Skills，采用现有Godot Skill及容器布局/可调字号/窗口尺寸回归，未安装重复工具。评估链接、实际改动与检查见EXTENDED_DEVICES.md。
