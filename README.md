# MoonDrain

[在线体验](https://yh8848.github.io/moondrain/) · [三分钟验收](docs/acceptance.md) · [English quickstart](docs/quickstart.en.md) · [下载原生 CLI](https://github.com/Yh8848/moondrain/releases/latest)

MoonDrain learns templates from single-line logs as they arrive. The MoonBit library keeps a bounded model in memory and returns template IDs, counts, and original parameters. A MoonBit Native CLI and a Node.js adapter stream files and stdin into the same engine.

[算法架构](docs/architecture.md) · [API 与配置](docs/api.md) · [测试](docs/testing.md) · [评估](docs/evaluation.md) · [验收](docs/acceptance.md)

[性能与容量报告](docs/performance.md)提供轻量训练、多模板检索、百万次淘汰、只读匹配及万模板恢复的三次独立运行结果。

**v0.12.0 兼容提示**　长前缀可触发版本 4 快照。请先升级所有读取端，再续训。普通前缀继续写入版本 3。[兼容范围和回退步骤](docs/api.md#模型格式与兼容)

## 快速开始

安装 MoonBit 后，在仓库根目录运行内置示例。

```sh
moon run cmd/demo --target wasm-gc
```

三条订单日志归入同一模板，计数从 1 增至 3。接着程序用新日志做只读匹配，订单命中模板 1，支付网关超时显示为 `unknown`。

[三个可运行案例](docs/workflows.md)演示按状态码统计故障、检查升级后的新日志和提取历史订单参数。[调参实测](docs/evaluation.md#按日志来源选择配置)说明降低阈值的收益与误合并风险。

从 GitHub Release 下载对应系统的原生 CLI，或安装 MoonBit 工具链和平台 C 编译器后从源码运行。Windows 原生构建使用 MSVC。以下命令在仓库根目录执行：

```sh
moon run cmd/moondrain --target native -- train --input examples/orders.log --model _build/orders.json
moon run cmd/moondrain --target native -- match --input examples/next-release.log --model _build/orders.json
moon run cmd/moondrain --target native -- explain --input examples/next-release.log --model _build/orders.json
```

安装为命令行工具可使用 `moon install ./cmd/moondrain`。本地构建环境缺少原生编译器时，可使用 Node.js 24 适配器：

```sh
moon build cmd/bridge --target js --release
node cmd/moondrain.cjs train --input examples/orders.log --model _build/orders.json
node cmd/moondrain.cjs match --input examples/next-release.log --model _build/orders.json
```

训练得到一个模板 `User <*> completed order <*> in <*> ms`，共出现 3 次。匹配输出两条 JSONL 记录。已知订单日志带有模板 ID 和参数，支付超时日志的 `event` 为 `null`，`message` 保留原文。

| 命令 | 用途 |
| --- | --- |
| `train --model FILE [--resume]` | 训练并保存 JSON 模型，或继续训练已有模型 |
| `match --model FILE` | 只读匹配，每个非空输入行输出一条 JSONL 记录 |
| `analyze [--top N]` | 临时聚类并输出频次排序的 JSON 数组 |
| `inspect --model FILE [--top N]` | 读取已有模型的模板统计 |
| `explain --model FILE` | 查看候选分数与实际只读匹配原因 |
| `validate --model FILE` | 校验模型格式和内部一致性 |
| `export --model FILE [--top N]` | 导出 JSON 模板统计 |
| `stats --model FILE` | 查看处理量、模板创建量、淘汰量和树节点数 |
| `diff --model OLD --other NEW` | 比较去重后模板文本的增加、删除和保留 |

训练、匹配和分析使用 `--input FILE` 指定文件。省略或使用 `--input -` 时读取标准输入。训练和分析接受 `--threshold`、`--depth`、`--max-children` 和 `--capacity`。恢复训练使用模型中的参数。未知事件是正常输出，I/O、配置或模型错误返回非零退出码。训练成功后才替换目标模型文件。

训练、分析、检查和导出可用 `--format json|csv|table` 选择模板统计格式。JSON 为默认值，表格使用 Tab 分列，CSV 始终带表头。

CLI 读写的模型文件上限为 64 MiB，包含 UTF-8 JSON 和末尾换行。续训超限时命令失败，旧模型仍可读取。可用较小的 `--capacity` 从原始日志重新训练。

`train`、`analyze` 和 `match` 遇到超限输入、分隔后为空的内容或无效 UTF-8 时，向标准错误输出行号和原因并退出，退出码为 1。流式匹配已经输出的记录仍然有效。可用 `explain` 逐行查看 `input_limit` 和 `blank`。空白行会跳过，行号按输入文件计数。

### 输入与参数约定

日志文件和标准输入均使用 UTF-8。LF、CRLF 和单独的 CR 都是行分隔符。程序只移除流开头的一个 BOM，保留正文中的 U+FEFF。空行仍占用行号。配置和模型文件请保存为无 BOM 的 UTF-8 JSON。

选项采用 `--名称 值`，每项最多出现一次。使用 `train --help` 可查看帮助。整数使用十进制数字，除 0 外首位必须非零。阈值支持 `0.7` 和 `7e-1`，范围为 (0, 1]。分支上限 `--max-children N` 包含一个通配分支名额，字面量分支最多有 N−1 个。参数解析失败时命令退出码为 1。

## 在 MoonBit 中使用

```sh
moon add Yh8848/moondrain@0.12.0
```

在使用方的 `moon.pkg` 中导入 `"Yh8848/moondrain"`：

```moonbit
let engine = @moondrain.Engine::new(capacity=1024).unwrap()
let event = engine.learn_event("User 2048 completed order 9302 in 238 ms")
let known = engine.match_line("User 4096 completed order 7612 in 162 ms")
let report = engine.summaries()
let restored = @moondrain.Engine::restore(engine.snapshot())
```

`learn_event` 返回模板和有序参数。每个参数有零基 token 下标、原始值和类型。`snapshot` 返回 JSON 值，`restore` 校验后重建独立模型。核心库只依赖 MoonBit 标准库。

## 算法与限制

Drain 树先按 token 数量分组，再按固定上限的前缀深度索引。字面量分支达到上限后走通配分支。训练相似度以同位置相等的 token 数除以总 token 数，泛化通配符不计入分子。阈值包含等号，同分选择最早创建的模板。只读匹配要求常量与掩码类型一致，在匹配候选中优先选常量和类型约束更多的模板。

模型容量默认为 1024，满载时淘汰最久未训练命中的模板。双向 ID 链表使淘汰定位与更新平均为 O(1)。只读查询不改变模型。快照保留当前树路由、训练时钟、模板 ID 和计数，使恢复后继续训练可复现。模型由一个写入者使用。

内置掩码识别独立的有符号整数、普通小数、科学计数法、十六进制数、IPv4、冒号十六进制 IPv6、UUID、MAC 和 UTC 时间戳（YYYY-MM-DDTHH:MM:SSZ）。带端口的地址、带区域 ID 的 IPv6 和 IPv4 混合表示按普通文本处理。分词使用空格、Tab 和换行符，可通过 Settings 增加分隔符、自定义前后缀掩码及保护 token 位置。CLI 以 `--config examples/preprocessing.json` 传入完整配置。

等长日志也可能因前缀或阈值被拆分，关键状态码需要按位置保护。默认限额为行长 1 Mi、4,096 个 token、单 token 长度 64 Ki。超限输入返回 None，CLI 训练报告非零退出码。参阅[评估与复现](docs/evaluation.md)中的数据差异。处理边界是单进程、单行文本的模板挖掘。

## 验证

```sh
moon test --target wasm-gc
moon test --target js
moon build cmd/bridge --target js --release
node --test cmd/cli.test.cjs
moon run cmd/demo --target wasm-gc
```

[评估与复现](docs/evaluation.md)提供数据来源、与 Drain3 的对照、吞吐量和内存记录。[Drain 论文](https://doi.org/10.1109/ICWS.2017.13)是算法来源，[Drain3](https://github.com/logpai/Drain3)（MIT）用于独立对照。项目采用 [MIT 许可证](LICENSE)。

## 网络地址预处理

默认使用预处理版本 1。通过 `Engine::new(mask_profile=2)` 或训练、分析命令的 `--mask-profile 2` 启用网络版本。它可识别 `192.0.2.1:443`、`::ffff:192.0.2.1`、`fe80::1%eth0` 和 `[fe80::1%eth0]:443`。端口必须为 1–5 位十进制数字，数值在 0–65535。作用域标识支持 ASCII 字母、数字、下划线、点和连字符。

参数保留完整 token 的原始值，端点类型分别为 ipv4_endpoint 和 ipv6_endpoint。模型自动保存预处理版本，恢复训练使用保存的版本。
