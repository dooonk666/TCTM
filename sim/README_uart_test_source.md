# 串口独立发送测试

测试通路：`uart_test_source -> tx_module_tx -> tx_serial(D14)`。
复用原有 UART 和 FIFO，不经过 `symbol2bit` 或射频接收链路。

`rtl/top/TCTM_uplink_top.v` 的 `UART_TEST_MODE` 当前默认为 `0`，使用 `symbol2bit` 接收机数据，测试源不实例化。
需要固定数据测试时设为 `1`，并重新生成、下载 bit 文件；测试完成后设回 `0`，重新生成、下载。
测试复位只等待主时钟 MMCM 锁定，不等待 AD9361 初始化。

115200、8 数据位、无校验、1 停止位、无流控。主时钟锁定约一秒后，
周期发送以下十字节（约每秒一次）；串口助手应使用十六进制显示：

```text
1A CF FC 1D 55 AA 00 FF 0D 0A
```

这是短测试序列，不是 1034 字节遥测帧，不应用遥测帧解析器判断其有效性。

## 原理图连接

依据用户提供的 YHD08_01 V1.0 原理图第 4、6 页：

- 主时钟约束已恢复原工程的 G22。之前改为 E11 的依据不足，该改动已撤回；板上是否存在有效时钟应通过测量或上板验证确认。
- 原理图第 4 页 G22 的网络名是 `GCLK_CONFIG`，F22 是 `GCLK`；OSC3 的 25 MHz 输出经 R17 接 `GCLK`。
- E11 的 `CLK_25MHZ_FPGA_1` 来自以太网 PHY 电路（第 5 页），不能仅凭网络名认定可以替代当前主时钟。
- 若下载后全部 ILA/VIO 均不可见，应先核对调试入口 dbg_hub 的时钟。其 clk_40MHz 来自主时钟 MMCM。
- D14：`422_TXD1`，接 U21 MAX3490 的 DI。
- U21 输出 `RS422_1_T+` / `RS422_1_T-`，分别接 J3 第 28 / 29 脚。
- J3 第 27 脚为 GND；电脑侧使用 USB-RS422 的接收正、负端与地。
- 当前管脚通路不是 J3 的 RS232 通路，也不是裸 TTL 串口。

## 使用

在当前打开的 Vivado 工程 Tcl Console 执行：

```tcl
source E:/k7_clean/scripts/prepare_uart_test.tcl
```

然后重新综合、实现、生成 bitstream 并下载。旧 bit 文件不包含此测试源。
`scripts/`、`reports/` 按项目要求仅保留在本机，克隆仓库不包含这些辅助脚本。
注册脚本会报告现有 UART FIFO XCI 位于 build/ 的历史布局问题；本次保持该 IP 参数和位置。

## 仿真

本地 PowerShell 执行 `./scripts/run_uart_test_source_sim.ps1`。
使用真实 `tx_module_tx` 和已生成 FIFO 模型，按标称 115200 波特率从 TX 波形解码两组数据，
检查起始位、停止位、字节顺序和源模块在背压下保持数据的行为。
PASS 标记：`UART_TEST_SOURCE_PASS`。
