# 第 1 课：从代码到芯片，读懂 Vivado 界面与当前报告

日期：2026-11-19。版本：Vivado 2020.2。器件：xc7k325tffg676-1。顶层：TCTM_uplink_top。

本课目标：能解释截图中的主要区域，找到当前工程的资源和时序结论，并知道怎样重新生成报告。

## 1. 先建立设计流程的地图

```text
Verilog 源码 + IP 配置 + XDC 约束
                 ↓
Elaboration：展开模块、参数和连接
                 ↓
Synthesis：综合，得到 LUT / FF / DSP / RAM 等组成的网表
                 ↓
Implementation：优化、布局、布线，决定实际放哪里、怎样连接
                 ↓
Timing / DRC / Power 等检查和分析
                 ↓
Generate Bitstream：生成用于配置 FPGA 的文件
                 ↓
Hardware Manager：连接硬件，下载并调试
```

Verilog 描述的是硬件。不同 always 块所描述的硬件可以同时工作；代码不会像普通软件那样按整个文件从上到下逐句执行。

**生成 bitstream 成功，表示文件生成完成；不代表功能、时序和所有接口检查都通过。** 这是理解你当前截图最重要的一点。

## 2. 你的截图在展示什么？

![用户提供的 Vivado 实现界面](images/vivado_implemented_design_20261119.png)

| 位置 / 名称 | 它在展示什么 | 初学时怎么用 |
|---|---|---|
| 顶部 IMPLEMENTED DESIGN | 当前打开的是实现后的设计 | 分析实际布局和布线，不是直接编辑 RTL 的页面 |
| 右上 write_bitstream Complete | 生成 bitstream 这个步骤完成 | 继续检查 Timing、DRC，不能只看这个绿勾 |
| 最左 Flow Navigator | 从管理源码到下载调试的流程入口 | 按下面第 3 节找操作 |
| 左上 Sources | 设计源码、约束、仿真文件等 | 从顶层展开，找你写的模块 |
| 左上 Netlist | 综合/实现后的逻辑层次与硬件对象 | 连接代码中的模块和实际硬件 |
| 中间 Device | 芯片物理资源及当前布局/连线的可视化 | 选中模块或时序路径，观察放在哪里 |
| 中间 Project Summary | 工程、器件、运行结果的概览 | 快速确认顶层、器件、资源、时序摘要 |
| 左下 Tile Properties | 当前选中的物理 tile 的属性 | 看名字、类型、坐标和所在时钟区域 |
| 底部 Power | 功耗估算报告 | 看总功耗、组成、估算条件和可信度 |
| 底部 Timing / DRC / Methodology | 时序、设计规则、设计方法检查 | 按问题类别查看，而不是把所有 warning 当成同一种问题 |

### 2.1 中间黑底的 Device 图

这是芯片的物理地图。图中的 X0Y0、X1Y3 等标识是时钟区域编号，表示物理区域，不是源码的行列。

密集的青色图形是当前显示设置下的布局/布线图形。颜色会受选择、高亮、图层和显示模式影响，**仅凭颜色和形状不能判断拥塞、速度或模块功能**。黑色背景也不等于可以直接换算成“未用资源百分比”。

实际操作：在 Netlist 选中一个模块，使用右键中的 Schematic 或定位到 Device 的相关操作；查看层次和物理位置。具体菜单名称随所选对象变化，可悬停图标看提示。初学阶段先学会选中、缩放、取消选择，不要拖动物理单元或设置位置约束。

### 2.2 左上为什么全是 LUT2？

例如 `si5[1][3]_i_3 (LUT2)`：

- 括号里的 LUT2 表示一个使用两个逻辑输入的查找表原语，不是“第二层 LUT”。
- 前面的名字通常由综合工具根据源信号和逻辑生成，可能与源码名称相似，但不是严格的一一对应关系。
- 当前列表是硬件对象；想读 Verilog，切回 Sources，打开相应源文件。

### 2.3 左下 Tile Properties 为什么写 CLBLM_L_X26Y43？

这是一个物理 tile 的名称，包含资源类型、位置等信息。Row / Column 是物理网格位置；Clock Region 是所属时钟区域。

Properties 会随选择对象改变：选 tile 看 tile，选寄存器看寄存器，选 net 看网络。它不是固定的“整个工程属性窗口”。

界面流程参考：[Vivado 2020.2 IDE 工作方式](https://docs.amd.com/r/2020.2-English/ug892-vivado-design-flows-overview/Working-with-the-Vivado-Integrated-Design-Environment-IDE)。

## 3. 左边 Flow Navigator 按钮逐个认

| 分组 | 入口 | 意义 |
|---|---|---|
| Project Manager | Settings | 设置顶层、器件、运行参数等 |
| Project Manager | Add Sources | 添加 RTL、约束或仿真文件 |
| Project Manager | IP Catalog | 查找、配置 IP；本项目创建 IP 要遵守目录约定 |
| IP Integrator | Create Block Design | 图形化连接 IP；纯 RTL 工程不必使用 |
| Simulation | Run Simulation | 运行 testbench，看行为和波形 |
| RTL Analysis | Open Elaborated Design | 查看参数展开后的结构，先查连接是否合理 |
| Synthesis | Run Synthesis | 把 RTL 和 IP 综合成网表 |
| Synthesis | Open Synthesized Design | 查看综合后结构和早期资源、时序 |
| Implementation | Run Implementation | 对网表优化、布局、布线 |
| Implementation | Open Implemented Design | 打开已有实现结果；通常不需要因此重跑实现 |
| Implementation | Constraints Wizard / Edit Timing Constraints | 辅助建立或编辑约束，约束必须来自真实接口要求 |
| Implementation | Report Timing Summary | 看时序是否满足、最差路径在哪里 |
| Implementation | Report Clock Networks | 看时钟从源头经缓冲器到负载的分布结构 |
| Implementation | Report Clock Interaction | 看两个时钟之间的路径及分析关系 |
| Implementation | Report Methodology | 检查时钟、CDC、约束等设计方法问题 |
| Implementation | Report DRC | 检查器件和实现规则 |
| Implementation | Report Noise | 分析支持范围内的噪声相关问题，如同时开关噪声；不是无线信号的信噪比报告 |
| Implementation | Report Utilization | 看各类资源的占用，可按模块展开 |
| Implementation | Report Power | 根据活动率与环境等条件估算功耗 |
| Implementation | Schematic | 用逻辑连接图查看电路；与 Device 的物理地图用途不同 |
| Program and Debug | Generate Bitstream | 生成 FPGA 配置文件 |
| Program and Debug | Open Hardware Manager | 连接下载器、配置 FPGA、使用 ILA/VIO |

打开设计后的交互报告与磁盘上的文本报告是不同的载体。磁盘 `.rpt` 便于保存和阅读；在当前设计中重新运行报告，便于点击路径和硬件对象。[参考：打开设计与查看报告](https://www.xilinx.com/support/documents/sw_manuals/xilinx2020_1/ug893-vivado-ide.pdf)

## 4. 底部标签为什么这么多？

| 标签 | 用途 |
|---|---|
| Tcl Console | 输入命令；很多 GUI 操作也会显示对应命令，适合边操作边学习 |
| Messages | 按严重级别、步骤、消息编号查看问题；双击可进一步定位 |
| Log | 运行的文字记录，适合查步骤、错误上下文和工具采取了什么动作 |
| Reports | 已生成报告的入口，按运行或报告类型组织 |
| Design Runs | 查看 synth_1、impl_1 的状态、进度和结果；留意是否标记 Out-of-date |
| Timing / Power 等 | 已打开的具体交互报告 |

Error 通常导致相关步骤无法继续；Critical Warning 表示严重问题，需要逐项处理；Warning 表示需要解释和评估的情况。严重级别不是设计正确性的完整证明，应结合具体消息和电路判断。

## 5. 当前工程：报告已经有了

本次读取了 `build/k7_clean.runs/impl_1/` 下 2026-11-19 10:27—10:31 左右生成的报告和 routed checkpoint。

随后只读打开该 checkpoint，补导出按模块资源、完整时序、时钟关系与 CDC 报告，放在本机：

```text
E:/k7_clean/reports/learning_20261119_112913/
    utilization_hierarchical.rpt
    timing_summary.rpt
    clock_interaction.rpt
    cdc.rpt
```

这些结果描述这份实现快照，不会自动包含后续 RTL 修改。打开工程后若 Design Runs 显示 Out-of-date，需重新综合/实现再评估新代码。本次没有修改 RTL、IP 参数或 XDC，没有重新布局布线。

### 5.1 当前资源，与前一次小表已经不同

| 资源 | 当前实际用量 | 器件总量 | 占用率 |
|---|---:|---:|---:|
| LUT 总数 | 34,020 | 203,800 | 16.69% |
| FF | 48,178 | 407,600 | 11.82% |
| BRAM Tile | 114 | 445 | 25.62% |
| DSP | 43 | 840 | 5.12% |
| Bonded IOB | 41 | 400 | 10.25% |

BRAM 为 110 个 RAMB36 加 8 个 RAMB18，折算 114 个 36 Kbit 块。LUT 总数中包含 28,487 个逻辑 LUT、711 个分布式 RAM LUT、4,822 个移位寄存器 LUT。

所以不能继续拿前一次截图中的 11,250 LUT / 3 DSP 当作当前实现结果，也不能据此推断是哪一次修改导致变化。

### 5.2 当前时序：没有完全通过

| 指标 | 当前值 | 解释 |
|---|---:|---|
| WNS | −2.298 ns | 建立/恢复时间相关的最差余量为负 |
| TNS | −6.019 ns | 违规终点的最差负余量之和 |
| 违规终点数 | 4 | 不是所有路径都失败 |
| WHS | +0.023 ns | 当前报告中的最差保持相关余量为正 |
| THS | 0 ns | 当前保持相关分析没有负余量 |
| WPWS | +3.090 ns | 当前最差脉宽相关余量为正 |
| no_input_delay | 13 个端口 | 缺少输入延迟要求，需要按接口性质检查 |
| no_output_delay | 16 个端口 | 缺少输出延迟要求，需要按接口性质检查 |

报告明确写着 `Timing constraints are not met.`。缺 I/O 延迟不等于这些端口每一个都应套同样的约束，但必须逐一解释，不能假装已经完整验证了外部接口。

主要时钟：板上输入 25 MHz；主时钟 IP 生成 40 MHz 和 125 MHz；AD9361 接收相关时钟在当前约束中约 24.552 MHz。40 与 125 MHz 出自同一主时钟 IP，不应因为频率不同就一概当作异步。

### 5.3 两种“紧路径”，要分开读

**A：已经违规的跨时钟/复位路径。**

最差路径从 `RST_manager_inst/rst_Transmitter_reg` 到 `receive_data_buf` 的复位延迟链，源时钟为 40 MHz，目的时钟为 AD9361 接收时钟。数据路径只有 1.162 ns、逻辑层数为 0，但当前分析的边沿间要求只有 0.080 ns。

这里首先要检查两侧时钟的真实关系和复位 CDC 结构；这不是“乘法器太慢”。补导出的 CDC 报告也把这一条列为 `CDC-1 Critical`，未知的单比特跨域结构。代码里的延迟链被映射出了 SRL，不能把“写了四拍”直接当成可靠同步器。

另外 3 个违规终点是顶层 `rec_rst_sync[0:2]/PRE` 的恢复时间检查，最差 −1.240 ns。现有代码采用异步置位、同步释放并带 ASYNC_REG 属性；CDC 报告识别到 3 个复位同步端点。后续要核对复位源、同步结构和适当的约束边界，不能一看到 recovery 违规就删除同步链或随意屏蔽整个时钟域。

**B：还通过，但余量很小的 125 MHz 域内运算路径。**

```text
DTTL_Integrator.entire_out
             ↓
DTTL_PD 中的绝对值 / 参考幅度选择 / 舍入与符号处理等逻辑
             ↓
div_dividend_data 寄存器
```

- 要求：8.000 ns，也就是 125 MHz。
- 数据路径：7.625 ns，其中逻辑 3.633 ns、布线 3.992 ns。
- 逻辑层数：19，包括 12 个 CARRY4。
- 余量：+0.291 ns。

这是后续讲流水线优化的好例子。**当前约束下通过，但不意味着可以直接提高到更高频率。** 也不能用跨时钟的 −2.298 ns 去套一个公式，计算“整个设计最高频率”。

时序字段参考：[时钟关系表列含义](https://docs.amd.com/r/en-US/ug906-vivado-design-analysis/Table-Columns)。

### 5.4 实现完成，不等于检查全部通过

Route Status：71,533 条需要布线的 net 已全部布通，routing errors = 0。

但 DRC 仍有 55 项结果，包含 Warning 和 Advisory，不是 55 个致命错误；例如缺少 CFGBVS/CONFIG_VOLTAGE 属性，以及 RAM 异步控制相关警告。其中规则达到显示上限，不宜把当前展示数量理解成完整问题总量。

Methodology 有 TIMING-6/7/8 Critical Warning，指向主时钟与 AD9361 时钟的关系；还包括 I/O 延迟、同步链布局和 CDC 等问题。查看时先看 Summary，再展开 Details 和涉及的对象，不能只按总数量判断。

## 6. 截图下面的 Power 怎么看？

截图与当前功耗报告对应的主要数值：

| 字段 | 当前显示 | 含义 |
|---|---|---|
| Total On-Chip Power | 0.675 W | FPGA 芯片内部的估计总功耗，不是整块板的功耗 |
| Dynamic | 0.507 W | 由信号翻转、时钟活动等产生的动态功耗估计 |
| Device Static | 0.168 W | 静态功耗估计 |
| Design Power Budget | Not Specified | 未设置设计功耗预算，不代表功耗为零 |
| Power Budget Margin | N/A | 没有预算，无法给出预算余量 |
| Junction Temperature | 26.3°C | 按分析条件推算的结温，不是板上实测温度 |
| Thermal Margin | 58.7°C | 当前估算条件下距工具采用的结温限制的余量 |
| Effective θJA | 1.9°C/W | 当前模型采用的有效结到环境热阻 |
| Power supplied to off-chip devices | 0 W | 当前模型中该项为零，不表示外部器件不耗电 |
| Confidence Level | Low | 活动率等输入信息不足，估算可信度较低 |

右侧第一个堆叠条的 75% / 25% 是动态 / 静态功耗比例；旁边彩色条是动态功耗内部的组成，例如 MMCM 约 43%。**这些不是资源占用率，也不是速度百分比。**

左侧 Hierarchical 按模块拆功耗；Clocks 是时钟相关；Signals 是网络翻转相关；Logic、BRAM、DSP 是不同资源的功耗项。Power Supply 按电源轨列出估计需求。

本次报告没有仿真活动文件，I/O Activity 为 Low。后续应根据真实工作负载导入 SAIF 或补充合理活动率，并核对电压、环境和散热条件，才能提高估算价值。[参考：功耗估算输入与可信度](https://www.xilinx.com/content/dam/xilinx/publications/presentations/c_D2_04_Power.pdf)

## 7. 现在跟着点：本课动手路线

1. 打开 `build/k7_clean.xpr`，在 Design Runs 检查 impl_1 状态。已有完整结果时点击左侧 **Open Implemented Design**。
2. 点击 **Report Utilization**。在选项中启用 Hierarchical（层次统计），生成报告，找到 `u_rec_top → u_acq_top → u_store / u_coh / u_fft`。父行通常包含子模块，不能把父行和子行相加。
3. 点击 **Report Timing Summary**，看 Design Timing Summary，再看 Check Timing、Intra-Clock Paths、Inter-Clock Paths 和 Other Path Groups。
4. 在 Inter-Clock 的 40 MHz → AD9361 时钟组，打开 setup 路径列表，找到 −2.298 ns 的路径，读 Source、Destination、Requirement、Data Path Delay。
5. 在 Other Path Groups 中看 async_default 的 recovery 违规；再到 Intra-Clock 中找 125 MHz → 125 MHz，查看 +0.291 ns 的路径。
6. 选择一条路径，右键查看 Schematic 或在 Device 中定位。观察“逻辑连接图”和“物理地图”是两种视角。
7. 点击 Report Methodology、Report DRC，练习从摘要进入具体警告，不要直接修改或屏蔽它们。
8. 回到 Power，确认这是功耗估算，并点击 Confidence Level 查看输入数据质量。

不同报告的导航标签和右键菜单会随对象变化；如果窗口布局乱了，可以使用右上布局选择器恢复 Default Layout。

## 8. 如果以后没有报告，怎样生成？

- 只有 RTL：先 Run Synthesis。成功后可以 Open Synthesized Design，查看早期资源和时序。
- 已综合、没实现：Run Implementation。完成后 Open Implemented Design，再生成 Timing Summary / Utilization / Power / DRC 等。
- 只想查看报告：已有实现结果时，不需要为了查看而重新 Generate Bitstream。
- 修改过 RTL / IP / XDC：重新运行受影响的综合、实现，确保报告来自新结果。此时不要把旧 checkpoint 的报告当成新代码的验证结果。

在打开设计后，可以在 Tcl Console 输入：

```tcl
report_timing_summary -report_unconstrained -max_paths 10
report_utilization -hierarchical -hierarchical_depth 5
report_clock_interaction
report_cdc -details
report_drc
report_methodology
report_power
```

本机也准备了 `E:/k7_clean/scripts/export_learning_reports.tcl`：

```tcl
source E:/k7_clean/scripts/export_learning_reports.tcl
```

若当前没有打开设计，脚本读取既有 routed checkpoint；已有设计时报告当前打开的设计。每次在 reports 下创建带时间戳的新目录，不修改工程和源码。脚本与 reports 按项目约定保留在本机，不属于仓库克隆可获得的资料。

## 9. 第一课小练习

先不改电路，完成三个观察任务：

1. 在资源报告找到 `u_store`，说出它用了多少 RAMB36；说明这个数为什么不能和包含它的 `u_acq_top` 再相加。
2. 在时序报告分别找到 −2.298 ns 和 +0.291 ns，指出它们属于跨时钟还是同一时钟，并说出起点、终点。
3. 用一句话解释：为什么右上角显示 bitstream Complete，仍不能说当前时序完全通过？

自查：u_store 是 44 个 RAMB36；第一条是跨时钟复位路径，第二条是 125 MHz 域内 DTTL 运算准备路径；生成文件成功与通过时序检查是不同事情。

下一课从 `coh_sum` 的一小段代码开始，按时钟沿推演非阻塞赋值，理解为什么七层加法并不需要在同一拍全部算完。
