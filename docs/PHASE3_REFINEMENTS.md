# Phase 3 改进验收：刻度、端点、反馈与非理想模型

2026-10-09，响应用户五项修改。本次不进入 Phase 4。

## 当前行为

| 器材/量程 | 正向格数 | 每小格 |
| --- | --- | --- |
| A：3 A | 30 | 0.1 A |
| A：0.6 A | 30 | 0.02 A |
| V：3 V | 30 | 0.1 V |
| V：15 V | 30 | 0.5 V |

0–1 A（A高档）和0–1 V（V低档）均为10格。每大标号间也均为10格。原来20格及非方形贴图造成的角度偏差已修复；物理表面坐标、圆心、轴心和角度由 `assets/models/meter_scale.json` 定义，贴图生成器、Blender和运行时共同读取。2K贴图、嵌入GLB与可编辑 .blend 均更新。

指针接受真实reading/range作为目标，按阻尼振子显示晃动并收敛；数字读数不随装饰动画变化。不确定时隐藏，反向和超量程仍受机械限位。此惯性仅是表头展示，不是电路瞬态求解。

变阻器拖动拾取平面统一到滑片顶部；离端点1.5%内吸附0/1。左右按钮提供精确端点，属性显示A–滑片与B–滑片阻值。A和滑杆接入时左端0 Ω、右端20 Ω；B和滑杆相反。A/B接全长不随位置变化；C/D是同一导体。求解器零阻仍用精确0V约束，不加假小电阻。

烧断仅在状态边沿触发：0.26 s爆裂声、0.18 s闪光、16条火星、7团上升烟雾及“灯丝烧断！”文字。整个视觉约1.4 s结束，重复刷新不重复发声；换灯可再次烧断。音频为本地原创合成PCM，Compatibility可渲染，无网络资源。故障阈值仍为累计超额3 J的教学近似。

电源、A/V默认理想。右侧取消“理想”后可编辑：电源组**总内阻**默认0.5 Ω、A串联内阻默认0.1 Ω、V输入电阻默认3000 Ω。参数为教学设定而非实物标称值。切回理想后再次取消勾选会恢复上次正电阻；删除器材清理记忆。两档共用同一个设置的电阻，没有真实分流器/倍增网络。理想V的参数0表示无限阻抗，不是0 Ω短路。带内阻源的参数是电动势，U显示带负载端电压。

## 实际验证

命令：`python3 tools/verify.py --godot .tools/bin/godot`。

Godot 4.7.2 Stable，本机macOS / Apple M4 / Compatibility。**98项 / 4762条断言通过**，新增2项独立电学与5项生产场景集成测试。实际引擎导入、Skill lint、全资源加载、生产场景实例化、MNA示例、音频字节检查、120帧启动通过；无ERROR/WARNING。日志在忽略的 `artifacts/refinement-final-check.txt`、`artifacts/gut.log`。

- 纹理像素检查：每个正确刻度黑色，相邻半格位置留白；物理指针0/1/2/3校准和轴心一致。
- 惯性：目标更新不瞬移，出现衰减超调，最终精确停稳，30/120 FPS一致，无效/巨大dt保持有限。
- 旋转0.7 rad的变阻器真实生产SubViewport拖动到两端，位置精确0/1、底座不移；按钮与段阻值一致。
- 声效实际播放状态、WAV长度与一次触发；闪光/烟雾及定时销毁，换灯再烧可重复触发。
- 三种理想UI默认、参数更新、切换记忆与删除清理。
- 6 V源，内阻2 Ω，A内阻1 Ω，10 Ω负载与10 Ω V并联：等效5 Ω、总8 Ω，A=.75 A，V=3.75 V，源端4.5 V，V电流=.375 A；两量程及KCL/功率守恒验证。内阻短路限流3 A，理想源仍报短路。
- 音频inspect_audio实测44100 Hz、16-bit、0.26 s，peak=-5 dBFS、RMS=-21.11 dBFS、无削波、非静音；纳入同一CI入口。

本轮原生鼠标实际验证（不是push_input）：

1. 测量开发夹具中，滑片右端按钮显示A段20/B段0，左端按钮显示A段0/B段20；近看后直接拖动滑片两端，精确显示同一结果，底座未移动。
2. A取消理想，内阻0.1 Ω，回路I从.0833降到.0831 A；重新理想后恢复。
3. V取消理想并键盘输入10 Ω，跨灯读数从.5000降到.3333 V，输入电流.0333 A；恢复理想后返回.5000 V。
4. 源取消理想，0.5 Ω内阻使端电压3.0000降至2.9589 V，输出电流.0833降至.0822 A。
5. 恢复理想源并改为6 V、变阻器全长20 Ω，进入V特写，实际显示1.0000 V / 3 V档，稳定针与“1”刻度重合，每0–1段10格。

引擎截图 `artifacts/refined-calibration.png`、`refined-burned.png`、`refined-burn-smoke.png`已目视检查；烧断图片为开发夹具触发后的真实引擎帧，不是AI图片。音频字节和播放状态已验证，主观听感/课堂音量需用户实际试听；不声称机器验收证明已听过。

## 复现与用户验收

启动：`./tools/run.sh`；生产工程仍从空桌开始。选择电表后“表盘读数特写”，Esc返回；选择变阻器检查左右端；选择源/A/V切换理想、编辑内阻，核对读数变化。

可见测量开发夹具（不是产品预设或存档）：

```sh
.tools/bin/godot --path . --script tools/measurement_preview.gd
.tools/bin/godot --path . --script tools/measurement_preview.gd -- --view=calibration --capture=/absolute/calibration.png
.tools/bin/godot --path . --script tools/measurement_preview.gd -- --view=burned --capture=/absolute/burned.png
.tools/bin/godot --path . --script tools/measurement_preview.gd -- --view=burn-smoke --capture=/absolute/smoke.png
```

校准夹具6 V、20 Ω变阻器全长、10 Ω定阻、6 Ω灯及理想A串联，V跨灯：I=1/6 A，灯U=1 V，不烧断。

从空桌以默认灯跨理想6 V源，约2/3 s烧断，应能听到短促爆裂、看到闪光火星烟雾，约1.4 s后消失且灯保持熄灭；降到3 V再换灯恢复。反复换灯再烧应各触发一次，普通刷新不能反复响。

重建音频：

```sh
python3 .agents/skills/godot/scripts/assets/make_sfx.py --preset hit --seed 47 --duration 0.26 --peak-db=-5 --out assets/audio/lamp_burn.wav
```

完整重建模型流程仍见 PRODUCT_MODEL_ACCEPTANCE.md。仅重建仪表可在Blender命令后追加 `-- ammeter voltmeter`；局部模式不覆盖完整可编辑源，完整流程则更新该源。

Windows、核显、主观音量与教师课堂验收尚未完成；保存、撤销及发布仍留待Phase 4/5。未来导出时须将meter_scale.json作为非资源文件包含进包，并以导出程序实测校准；本轮未声称Windows便携包通过。
