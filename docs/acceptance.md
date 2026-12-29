# MoonDrain 验收复核

## 三分钟验收

**第 1 分钟，确认模板与参数。** 打开[在线实验室](https://yh8848.github.io/moondrain/)，选择订单服务升级。三条历史日志应学到一个模板。新订单命中 ID 1，参数依次为 `5120`、`9910`、`131`。支付超时显示为未知。切到模板统计，训练计数仍为 3。

**第 2 分钟，验证误合并。** 切换到结账状态码示例，查看模板统计。503 出现 3 次，200 出现 2 次，504 出现 1 次。取消示例配置后重新分析，状态码随其他数字一起被掩码，六行归入同一模板。此时 502 也会命中。点击“重置示例”恢复配置，502 再次显示为未知。可导出 JSON 核对两次结果。[示例配置](../examples/preprocessing.json)

**第 3 分钟，从源码验证。** 已装好 MoonBit 的评审可在仓库根目录执行以下命令。首次安装和下载源码的时间取决于网络。内置示例末尾应依次输出 `known #1` 和 `unknown`。测试摘要应显示零失败。

```sh
moon run cmd/demo --target wasm-gc
moon test --target wasm-gc
```

## 申报承诺与证据

| 申报项 | 核验动作与预期结果 |
| --- | --- |
| 在线学习、固定深度树、相似度 | [训练测试](../engine_test.mbt)验证模板泛化和 ID 稳定。[路由测试](../tree_test.mbt)覆盖分支溢出。[选择测试](../selection_test.mbt)核对阈值和并列规则。 |
| 动态掩码、模板计数、参数提取 | [订单参数](../parameters_test.mbt)检查原始值与顺序。[IPv4](../ipv4_test.mbt)及[网络字段](../network_test.mbt)检查类型和恢复结果。 |
| 有界模板与淘汰 | [容量测试](../tree_test.mbt)将容量设为 2，重新训练 alpha、只读匹配 beta 后插入 gamma，应淘汰 beta。[随机回归](../audit_wbtest.mbt)验证 LRU 和恢复。 |
| 持久化、恢复与续训 | [快照测试](../snapshot_wbtest.mbt)核对淘汰顺序和版本。[跨端回放](../tools/model-interop.cjs)校验续训与连续训练快照一致。[恢复测试](../tools/recovery.cjs)拒绝损坏模型并保留文件。 |
| 故障排查与频次排名 | [结账示例](workflows.md)使用状态码配置，排名第一的 503 占 3/6。 |
| 升级验证与只读匹配 | [匹配测试](../matching_test.mbt)核对命中和未知事件。[发布验证](../tools/release-check.cjs)比较只读操作前后的模型字节。 |
| 历史日志结构化 | [端到端测试](../tools/workflows.cjs)验证 JSONL 的模板 ID、参数位置和原值，以及 CSV 频次。 |
| 库、CLI、文件与标准输入 | [库示例](../README.md)、[原生冒烟测试](../tools/native-smoke.cjs)与 [CLI 集成测试](../cmd/cli.test.cjs)覆盖安装后的调用、标准输入训练、文件读取及 JSON 输出。 |
| Drain3 对照、标注日志质量与性能 | [评估报告](evaluation.md)列出共享场景和十组标注数据的聚类指标。[实测报告](performance.md)提供相同样本的吞吐量、峰值内存与复测脚本。 |

只读匹配中的未知表示当前模型未命中。模板淘汰、日志字段调整和历史样本不足都可能造成未命中。引擎处理单行文本，分布式采集、多行重组、存储检索和语义异常判定在申报范围之外。

| 维度 | 可复核内容 |
| --- | --- |
| 功能完整性 | 演示从原始日志学习模板、提取变量、计数并识别新版未知日志。CLI 可保存模型、恢复继续学习、检查模型和输出 JSONL。 |
| 工程质量 | [CI](https://github.com/Yh8848/moondrain/actions)运行多后端测试、CLI 集成测试及演示。回归覆盖阈值、并列、IPv4/IPv6/UUID、树分支溢出、LRU、错误模型和保存恢复一致性。 |
| 可解释性 | [README](../README.md)说明路由、评分、掩码与边界。[评估记录](evaluation.md)给出数据出处、比较配置、性能范围及不足。 |
| 用户体验 | CLI 自带 `--help`，可读文件或标准输入。示例数据可直接运行，未知事件有明确 JSONL 表示。 |

## 命令行演示

在装有 MoonBit 和 Node.js 24 的新副本根目录操作。训练会写入以下演示模型，请使用空闲路径。

```sh
moon build cmd/bridge --target js --release
node cmd/moondrain.cjs train --input examples/orders.log --model _build/acceptance-orders.json
node cmd/moondrain.cjs match --input examples/next-release.log --model _build/acceptance-orders.json
node cmd/moondrain.cjs inspect --model _build/acceptance-orders.json
node --test cmd/cli.test.cjs
```

训练输出订单模板，计数 3。匹配的第一条记录带有模板 ID 1 和三个有序参数，第二条记录的 `event` 为 `null`。随后检查模型，计数仍为 3。集成测试还验证恢复训练及读取失败时旧模型文件仍可使用。

## 复核已发布的原生程序

在仓库根目录使用 Node.js 和下载好的原生程序运行以下检查。Windows 请替换为对应的 .exe 路径，macOS 请使用 ARM64 文件。版本参数应与下载的标签一致。

```sh
moon build cmd/bridge --target js --release
chmod +x ./moondrain-linux-x86_64
node tools/release-check.cjs ./moondrain-linux-x86_64 v0.12.0
node tools/workflows.cjs ./moondrain-linux-x86_64
node tools/model-interop.cjs ./moondrain-linux-x86_64
node tools/recovery.cjs ./moondrain-linux-x86_64
node tools/cli-parity.cjs ./moondrain-linux-x86_64
```

脚本在临时目录中核对版本、订单模板、三个参数和未知事件，确认只读操作后模型文件逐字节不变，再比较恢复训练与一次性训练的完整 JSON 模型。[发布包验证工作流](https://github.com/Yh8848/moondrain/actions/workflows/release-check.yml)在三个系统上从 GitHub Release 下载程序，核对 GitHub 提供的 SHA-256 并运行同一检查。仓库维护者可在 Run workflow 中指定已发布的版本标签重测。

## 兼容与交付范围

核心库与平台 I/O 分离，MoonBit Native CLI 承载文件和标准输入，另保留 Node.js 适配器。模型使用 JSON，支持读取版本 1–4。默认写入版本 3，字面量路由键超过 1,024 个 UTF-16 代码单元时写入版本 4。续训前请先升级所有读取端，详见[模型格式与兼容](api.md#模型格式与兼容)。保存使用同一目录下的临时文件再重命名。模型写入按单写入者使用。

核心公开仓库采用 MIT 许可证。算法参考 Drain 论文，Drain3 和 LogHub 数据只用于评估。评估工具需要 Python，下载原生 CLI 后可直接运行。Node.js 适配器需先构建 JS 桥接层。

## 验收证据

完整数据复核可按[复测流程](evaluation.md#独立复核步骤)安装 Python 依赖并构建 JS 桥接层，执行 `python tools/evaluate.py --fresh --verify`。预期退出码为 0，首行包含 106 个场景与 525 步，后续十行各含 2,000 条有效日志。两种 SHA-256 和双方指标均参与比较。

| 验收项 | 复核方式 |
| --- | --- |
| 源码与安装 | GitHub Release 提供原生程序，Mooncakes 提供可安装的库。 [GitHub Release](https://github.com/Yh8848/moondrain/releases/latest) · [Mooncakes](https://mooncakes.io/docs/Yh8848/moondrain) |
| 正确性与恢复 | 核心测试包含 8,000 次固定种子容量淘汰与恢复操作。另以 2,400 次训练对照线性扫描并检查索引和恢复状态。 [测试说明](testing.md) |
| 跨平台兼容 | 复核 Linux、Windows、macOS ARM64 的 CI 作业及 Native、JS 快照互通测试。 [CI](https://github.com/Yh8848/moondrain/actions) |
| 真实数据与算法对照 | 十组标注数据共 20,000 行，并逐条比对 106 个合成场景的 525 个训练步骤。 [评估报告](evaluation.md) |
| 性能与容量 | 独立运行多模板、淘汰、只读匹配和万模板恢复，另有千万条合成日志的稳定性结果。 [性能报告](performance.md) · [千万条测试](evaluation.md#千万条稳定性测试) |

自定义掩码采用前后缀规则。IP 与时间戳识别范围见 [README](../README.md)。

使用 `--format csv` 或 `--format table` 可导出模板统计。 `match` 和 `explain` 继续按行输出 JSON。CSV 会转义模板中的双引号。

