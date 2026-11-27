# symbol2bit → UART 仿真

测试台：`sim/tb_symbol2bit_uart.v`（SystemVerilog）。不修改设计 RTL，不需要发送引脚，不运行射频接收前端。用正负符号代替 DTTL 输出，测试接线与顶层相同。

## 验证范围

- `symbol2bit`：MSB-first 判决打包、有效信号间隙、下游阻塞时保持字节、同一时钟交付旧字节并接替新字节、溢出保留旧字节、停用时清除部分字节、溢出保持、复位和零值判为 1。
- 集成：实际 `symbol2bit` → 实际 `tx_module_tx` → Vivado 生成的真实 `RS_422_transmit_fifo_tx` 仿真模型，工作于 125 MHz、115200 baud、8N1。
- 接收：测试台独立按 115200 的理想位周期，从实际 `tx_out` 检查起始位、LSB-first 数据和停止位，逐字节比对输入，只有解码后的字节才写入 `.bin`。
- 正常集成用例不应溢出；每个 1034 字节突发结束后等待发完，再发送下一帧。阻塞/溢出异常由隔离的第二个打包器实例测试，不污染导出文件。

## 导出的文件

| 文件 | 内容 | 上位机操作 |
|---|---|---|
| `uart_short.bin` | 8 字节：`1A CF FC 1D 55 AA 00 FF` | 原始接收页能看到；没有完整 CADU 行 |
| `uart_capture.bin` | 2 个完整 CADU，共 2068 字节，VCDU 已加扰 | 保持“VCDU 解扰”勾选；协议表应显示两行 |

两帧均为版本 1、SCID `B5`。其余预期值：

| 字段 | 第一帧 | 第二帧 |
|---|---|---|
| VCID | 1 | 2 |
| 虚拟信道帧计数 | 100 | 101 |
| 回放标志 | 0 | 1 |
| 遥控指令计数 | 7 | 8 |
| 秒内毫秒 | 100 | 101 |
| 秒计数 HEX | 12345678 | 12345679 |
| 数据域字节数 | 1017 | 1017 |

数据域第 `i` 字节为 `(i*37 + 帧序号) & 255`，帧序号从 0 开始。加扰序列每帧重置，同步码不加扰，序列开头检查为 `FF 48 0E C0 9A`。测试帧字节边界已对齐；本测试不宣称验证了上位机尚未实现的任意比特偏移找同步功能。

## 在 Vivado GUI 运行

1. 打开当前 K7 工程，在 Tcl Console 执行本机脚本：

   ```tcl
   source E:/k7_clean/scripts/prepare_symbol2bit_uart_sim.tcl
   ```

2. 确认仿真顶层为 `tb_symbol2bit_uart`，点击 **Run Simulation → Run Behavioral Simulation**。
3. 仿真打开后执行 `run all`。两个完整帧约需 **181 ms 的仿真时间**，默认的 1000 ns 不够。挂起检查可查看 `byte_data`、`byte_valid`、`byte_ready`、`fifo_full`、`overflow`、`tx`、`received_count`，以及 `u_unit` 的独立阻塞测试信号。
4. 最终应看到 `SYMBOL2BIT_UART_PASS`，没有 `$fatal`。
5. GUI 默认输出文件位于 `E:/k7_clean/build/k7_clean.sim/sim_1/behav/xsim/`。运行时可用 `+OUTPUT_DIR=<已存在的目录>` 改变输出目录；文件在仿真结束后关闭。

准备脚本会注册新测试台，设为仅用于仿真，并更改当前仿真顶层。原有 FIFO XCI 位于 `build/` 的已知布局问题会明确警告；本次不移动或修改其配置，其他布局错误仍会中止。后续仍需按照项目规则将其规范到 `ip/`。不要把生成的 stub 或网表当作维护源文件手动加入。

## 本机批量运行

本地 `scripts/`、`reports/` 不提交 Git；下面脚本只是当前机器的辅助入口，不保证克隆仓库后存在。

```powershell
& E:/k7_clean/scripts/run_symbol2bit_uart_sim.ps1
& E:/serial_gui/.venv/Scripts/python.exe -B E:/k7_clean/scripts/check_symbol2bit_uart_capture.py
```

批量输出位于 `E:/k7_clean/temp/symbol2bit_uart_sim/`；上位机核对报告位于 `E:/k7_clean/reports/symbol2bit_uart_host_check.json`。先在 FIFO IP 上生成 Simulation Output Products。

在上位机点击“打开记录”，选择上述 `uart_capture.bin`，保持解扰勾选，再切换“CADU 协议表”。此为离线验证，仿真不会自动连接电脑 COM 口。

即使没有本地脚本，也可在 GUI 中将测试台加入 Simulation Sources、将 File Type 设为 SystemVerilog、设置为仿真顶层，并让 Vivado 使用当前 FIFO IP 的仿真模型，再运行 Behavioral Simulation / `run all`。
