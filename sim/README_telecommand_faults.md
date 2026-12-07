# 解帧器误码、滑位、整帧反相测试

本轮不改实际设计 RTL；用户手动修改 `rtl/rx/telecommand_deframer.v`。
完整参考代码位于 `sim/reference/telecommand_deframer_fault_changes.txt`，它是文本参考，不会作为另一个模块加入编译。
TB 为 `sim/tb_telecommand_deframer_faults.v`，仿真 top 为 `tb_telecommand_deframer_faults`。
这是解帧器单测，不包含 DTTL、BRAM 或其他 IP，因此无需模拟每个比特的数百个积分采样。

## 本轮采用的 CRC 与加扰约定

用户已同意先按 CRC 占数据域位置、高字节先发进行实现，并要求加扰选项默认 1。
以下属于本轮明确采用的工作约定，还没有发送机实测向量证明其一致性：

- 软件数据域总长度仍为 32/64/128/256/512 字节，最后两字节为 CRC，高字节先发。
- CRC 输入为方式字及 CRC 前的数据域字节，不包括同步头、地址、CRC 自身、帧尾。
- CRC 多项式 `0x8005`（x^16+x^15+x^2+1），初值 FFFF，MSB first、不反射、最终不取反。
- 协议正文说方式字和数据域；图示对方式字的范围存在歧义。本轮采用正文，不宣称已消除协议歧义。
- `SOFTWARE_SCRAMBLED=0` 不加扰；`=1` 加扰，默认 1。CRC 在两档都检查，不是关加扰就关闭 CRC。
- 软件只对数据域（含 CRC）及帧尾连续加扰，初值 FF，从数据域第一位开始；同步头、地址、方式字保持明文。
- 扰码序列右移、取 bit0，反馈取 bit0^bit1^bit2^bit3^bit4^bit6。前 40 位是协议图中的 FF399E5A68。
- 直接指令不加扰、没有 CRC。检查两个 36 位副本一致，并属于 42 个合法 OC 码。
- 整帧反相是逐位 0/1 取反，不是反转比特顺序。接收先恢复极性，再解扰和校验。

`payload_data_o` 继续保留整个软件数据域，含最后两字节 CRC；`payload_length_o` 仍报告总长度。
后续业务层使用软件应用数据时需排除 CRC 两字节。
参考版只在完整帧尾和全部校验通过后发布 `frame_valid_o`；错误帧不发布，缓冲区中的临时数据不能作为有效指令执行。

## 用户修改顺序

1. 打开参考 txt，对照后自行修改实际 `telecommand_deframer.v`。参考文件包含完整同名模块，可复制完整内容，但不要把 txt 改成另一个参与编译的 `.v`。
2. 设计中主要新增：整帧极性恢复、软件逐位解扰、按字节累积 CRC、直接指令合法码表、发布前拒收条件。
3. 现有错误码 1=地址、2=方式字、3=帧尾；新增 4=直接指令不合法、5=软件 CRC 不符。
4. 本轮未新增接收超时检测；错误原因是实际失败的检查项，不声称仅凭错误码就能区分滑位与翻转。

无需修改 DTTL、积分器或 BRAM。
若需在接收顶层看丢包信息，把解帧实例原本悬空的错误输出接到内部线（以下由用户手动修改）：

```verilog
wire       decoded_frame_error;
wire [2:0] decoded_frame_error_code;
// 在原有解帧实例中连接：
.frame_error_o      (decoded_frame_error),
.frame_error_code_o (decoded_frame_error_code),
```

这些线可直接在层级波形/ILA中观察。需要向更上层输出时，再添加对应顶层端口。

## ModelSim / Vivado 使用

在已经打开的 Vivado 工程里执行：

```tcl
source E:/k7_clean/scripts/prepare_telecommand_fault_sim.tcl
```

它按 TB 参数刷新测试输入，source `configure_layout.tcl` 注册并检查规范路径，设置仿真 top；不更改当前目标仿真器，不启动仿真。
也可自行加入 TB，随后按工程要求 source `configure_layout.tcl`，将 TB 设为 Simulation Top。

ModelSim 加载后在 Transcript 输入：

```tcl
do E:/k7_clean/scripts/telecommand_fault_wave.do
restart -f
run -all
```

默认加扰档需要 TB 顶部 `parameter SOFTWARE_SCRAMBLED=1;`。
若改成 0，重新 source 准备脚本，或手动执行：

```powershell
./scripts/create_telecommand_fault_cases.ps1 -SoftwareScrambled 0
```

TB 会将同一个参数传给 DUT，并检查测试文件配置与参数一致，防止错用另一档输入。
参考版的 RTL 默认值保持为 1 即可，TB 可通过参数覆盖它。

## 覆盖及验收

共 533 个用例，逐用例不复位。每个用例包含“被测帧 → 128 位空闲 → 正常恢复帧 → 128 位空闲”。恢复帧与被测帧使用同一加扰设置，保留合法 CRC 和正常极性。
每个比特一个有效时钟，再留一个无效时钟；没有用省略 valid 来冒充删除比特：删除操作确实少发送一位，插入操作确实多发送一位。

- 47 帧原始正常输入，以及 47 帧整帧反相输入：必须接收，恢复后的全部字段和数据完全一致。
- 对 42 个直接指令的两个副本，分别选 0→1 和 1→0：必须丢弃，错误码 4。
- OC1 的完整 176 位帧，逐位各翻转一次：同步头损坏可无输出；地址/方式字/指令/帧尾必须拒收并按实际项报错。
- 两个副本都为相同非法码（全零）：必须丢弃，避免只比较副本一致就误接收。
- OC1、OC42 和五种软件帧，在同步头、地址、方式字、数据、帧尾中插入/删除一位：不得发布坏帧；不强行指定根因错误码。
- 上述七帧只在引导中插入/删除一位：后面完整的同步头和好帧必须仍然接收，不把引导滑位错误地当成坏包。
- 五种软件方式字，数据各选 0→1、1→0 注入：必须丢弃，CRC 错误码 5。
- 每个用例之后的正常恢复帧都必须接收，不能因前一坏包持续错位。

软件先生成 CRC、再加扰，最后注入异常。不会在注错后重算 CRC。
复杂错误组合、多位错误变成另一合法帧、未开始候选帧的“丢包计数”、接收超时等，不由本轮验收作保证。

输入为 `sim/data/telecommand_fault_stimulus.txt` 和 `telecommand_fault_config.mem`。
`telecommand_fault_cases.csv` 给出原始规范化帧、实际注入比特、错误位置及预期；原来的正常帧 CSV 未修改。

仿真工作目录输出：

- `telecommand_fault_results.csv`：每个用例 PASS/FAIL、接受数量、错误码掩码、恢复帧数量。
- `telecommand_fault_tx_bits.csv`：实际输入比特，phase 0=被测帧、1=空闲、2=恢复帧。
- `telecommand_fault_events.csv`：实际帧输出和错误事件。

533 个用例全部执行且比较通过后，控制台才出现 `TELECOMMAND_FAULT_TEST_PASS`。
本轮输入位数约 98 万位、仿真时间约 19.5 ms，但不包含真实 DTTL 和 Divider IP，不能用之前联合 TB 的耗时直接估计它。

以前的 DTTL 联合 TB 软件数据是无 CRC、无加扰的外层测试向量。启用这版 RTL 后，那些旧软件向量应被拒收；后续联合测试要同步更新发送编码，不能拿旧测试直接判断新 RTL 错误。
本轮没有自动修改那些旧的正常 TB/输入，也没有启动仿真。
