# Formal Verification Complexity 处理技巧总结

> 基于 JasperGold Abstraction Techniques 文档整理

---

## 1. 核心概念：Abstraction vs. Reduction

在处理 formal 复杂度时，首先需要区分两种基本策略：

| 维度 | Reduction（缩减） | Abstraction（抽象） |
|------|-------------------|---------------------|
| 设计行为是否保留 | **否** — 行为改变，部分行为不再可能 | **是** — 抽象模型是原始行为的超集 |
| 能否捕获所有原始bug | **否** — 被移除的行为相关bug会遗漏 | **是** — 所有原始行为仍然可能 |
| 是否会引入false failure | 不会 | 可能（建模不当时） |
| 实现难度 | 低（通常改参数即可） | 高（需精心建模避免false failure） |

**关键原则**：如果属性在抽象模型上被证明为真，那么它在真实模型上也保证为真。抽象模型描述的行为是真实模型行为的超集。

---

## 2. Complexity Manager — 识别复杂度来源

**作用**：显示设计统计信息，帮助了解 Cone of Influence (COI) 并定位复杂度来源。

**使用方式**：
- GUI：在 Property Table 中右键选择 `Complexity Manager`
- Tcl 命令：`complexity_manager -property <property>`

**关键功能按钮**：
- **COI**：仅显示 Cone of Influence（默认开启）
- **ASM**：包含所有 assumption 的 COI 元素（默认开启）
- **CP**：排除因常量传播而被消除的逻辑（默认关闭）
- **DT**：选择要显示的功能实体类型（MD arrays、complex arithmetic、counters、FSMs、FIFOs）

**应用场景**：通过 Complexity Manager 的数据来规划抽象策略，决定在哪里添加 cutpoint (stopat)、black-boxing 等。

---

## 3. Case Splitting — 环境约束简化

**原理**：通过约束简化验证环境，从而降低设计复杂度。

**方法**：
- 使用 assume 约束固定某些输入值（称为 "case"）
- 固定值约束（如输入引脚约束）通常最有效
- 约束可以使状态位变为常量，触发常量传播

**效果**：减小设计的 size 和 diameter。

**示例**：
```systemverilog
A1: assume property (mode == 2'b00);
```

这会将 mode 相关的状态空间从 145 个可达状态缩减到 83 个。

---

## 4. Constant Propagation — 常量传播

**原理**：如果 flop 的输入常量与其初始值相同，该 flop 可以被常量本身替代，从而消除一整条寄存器链。

**限制**：如果链中某个 flop 的初始值不同或未初始化（X），常量传播在该点停止。

**优化建议**：对于链中初始值不匹配的 flop，可以考虑将其初始值设为与传播常量一致（如设为 `1'b0`），从而使传播继续。

---

## 5. Counter Abstraction — 计数器抽象（重点）

### 5.1 为什么计数器是复杂度的根源

计数器本身不会产生复杂度，但当与其他设计操作交互时，会显著增加状态空间，对性能产生巨大影响。

### 5.2 自动计数器识别与抽象

**查找计数器**：
```tcl
abstract -counter -find
```
工具会报告当前 task 中的计数器列表，包含：
- 计数器名称
- Critical values（关键值：reset值、比较阈值、最大值）
- Disable condition（禁用条件）

**自动抽象命令**：
```tcl
abstract -counter [-task <task_name> | -env]
  (<signal_name> [-values <critical_value>*])+
  [-disable_condition <disable_condition>]
```

也可以通过 `get_design_info` 和 Complexity Manager 来识别计数器。

### 5.3 手动计数器抽象（使用 assumptions 替换）

当自动抽象不适用时，可以手动建模。步骤如下：

**Step 1 — 建立状态模型**：
- 分析计数器的关键值，确定需要区分的状态
- 创建一个足够宽的寄存器来枚举所有相关状态

例如，如果只关心 `MaxCount` 和 `MaxCount-1`，可以建立 3 个状态：
- State 1: `Cnt == MaxCount`
- State 2: `Cnt == MaxCount - 1`
- State 3: `Cnt < MaxCount - 1`

```verilog
module CntModel (clk);
  input clk;
  reg [1:0] CntState;
  wire [1:0] NextCntState;
  always @(posedge clk)
    CntState <= NextCntState;
endmodule
```

**Step 2 — 连接模型到 DUV**：
```tcl
analyze -repository 0 CntModel.v
elaborate -repository 0
connect CntModel i_CntModel -repository 0
```

**Step 3 — 定义状态转换 assumptions**：
```tcl
# 无 increment 时保持当前状态
assume {!inc => NextCntState == CntState}
# State 1 + inc → 回绕到 State 3
assume {inc && CntState == 1 => NextCntState == 3}
# State 2 + inc → State 1
assume {inc && CntState == 2 => NextCntState == 1}
# State 3 + inc → State 2 或保持 State 3
assume {inc && CntState == 3 => NextCntState == 2 || NextCntState == 3}
```

**Step 4 — 用 stopat 断开原始计数器，用 assumptions 驱动**：
```tcl
# 断开 RTL 中计数器的驱动逻辑
stopat cnt
# 根据模型状态驱动计数器值
assume {CntState == 1 => cnt == MaxCount}
assume {CntState == 2 => cnt == MaxCount - 1}
assume {CntState == 3 => cnt < MaxCount - 1}
# 确保模型不会进入非法状态
assume {CntState != 0}
```

### 5.4 Timer 快进抽象示例

对于 timeout 机制中计数器太大的问题（如 `TIMEOUT_VAL = 1000`），可以用 abstraction 允许计时器"快进"：

```tcl
stopat timer
assume {rst || heartbeat |=> timer == 0}
assume {!rst && !heartbeat && &timer |=> &timer}
assume {!rst && !heartbeat && ~&timer |=> (timer > $past(timer))}
```

这些 assumptions 保留了原始行为的可能性，但允许计数器跳过中间值直接到达关键点。

---

## 6. Design Size (Parameter) Reduction — 参数缩减

**方法**：
- 缩小数据宽度、FIFO 深度、memory 大小等
- 利用设计参数控制大小：`elaborate -parameter` 修改内部模块参数
- 使用 black-boxing 或 stopat 移除不需要的逻辑，并用 overconstrain 防止访问被移除的部分

**示例**：
```tcl
stopat mem[4:1023]
assume {req_addr < 4}
```

**注意**：Reduction 技术不安全，因为它改变了设计行为。建议优先使用 Abstraction。

---

## 7. Cutpoints and Abstract Models — 切断点与抽象模型

三种渐进方案，从简单到复杂：

### 7.1 纯 Stopat（最悲观）
逻辑不相关，且无论如何都不会引起 false failure：
```tcl
stopat arb.gnt
```

### 7.2 Stopat + Assumptions
逻辑不需要测试，但需要遵循基本规则以避免 false failure：
```tcl
stopat arb.gnt
assume -bound 1 {!arb.gnt}
assume {arb.req |=> $onehot(arb.gnt)}
assume {!arb.req |=> !arb.gnt}
```

### 7.3 Stopat + Abstract Model（最接近真实）
逻辑不需要测试，但需要遵循更复杂的规则：
```verilog
module fv_arb (...);
  // 抽象模型逻辑
endmodule
bind arb fv_arb fv_arb (.*);
```
```tcl
stopat arb.gnt
assume {arb.fv_arb.gnt == arb.gnt}
```

---

## 8. Initial Value Abstractions (IVAs) — 初始值抽象

**原理**：移除 flop 的初始值，允许验证从"warm"状态开始，从而减少达到关键场景所需的sequential depth。

**典型用法**：
```tcl
# 移除寄存器的初始值
abstract -init_value <register>
# 约束第一拍的值为合法状态
assume -bound 1 {<register value is valid>}
```

**关键挑战**：正确约束第一拍状态。建议：
- 在 SVA 中创建一个 `ok` 信号，包含所有 IVA 约束逻辑
- 在 Tcl 中只需 `assume -bound 1 ok`

**应用示例**：
- **Cache controller**：移除 valid 位的初始值，约束如果两个 way 都有效则 tag 必须不同
- **Linked list**：移除 head/tail 指针的初始值，允许链表从第一拍就"非空"，约束指针唯一性

---

## 9. 技巧选择决策流程

```
设计复杂度过高?
├── 使用 Complexity Manager 分析 COI
├── 识别复杂度来源 (counters? memories? arithmetic?)
│
├── 有大计数器?
│   ├── 自动: abstract -counter
│   └── 手动: stopat + state model + assumptions
│
├── 有大 memory/FIFO?
│   ├── 参数缩减: elaborate -parameter
│   └── stopat + overconstrain
│
├── 环境可简化?
│   └── Case Splitting: assume 固定模式/配置
│
├── 需要跳过reset序列?
│   └── IVA: abstract -init_value + bound 1 约束
│
└── 有不相关的复杂逻辑?
    └── Cutpoint: stopat ± assumptions ± abstract model
```

---

## 10. 最佳实践总结

1. **先分析再行动**：始终先用 Complexity Manager 了解复杂度分布
2. **优先 Abstraction 而非 Reduction**：Abstraction 保留原始行为，证明结果更可靠
3. **计数器是第一优先处理目标**：它们通常是 sequential complexity 的首要来源
4. **Case Splitting 简单有效**：固定配置/模式值可以显著缩小状态空间
5. **IVA 减少 sequential depth**：让验证从中间状态开始，大幅缩短到达目标场景的路径
6. **Cutpoint 的粒度可调**：从纯 stopat 到完整抽象模型，根据需要选择合适的精度
7. **注意 false failure**：每次抽象后都要检查是否引入了假失败，特别是 assumption 是否过度约束
