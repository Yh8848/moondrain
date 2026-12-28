# MoonDrain 验收复核

| 维度 | 可复核内容 |
| --- | --- |
| 功能完整性 | 演示从原始日志学习模板、提取变量、计数并识别新版未知日志。CLI 可保存模型、恢复继续学习、检查模型和输出 JSONL。 |
| 工程质量 | [CI](https://github.com/Yh8848/moondrain/actions)运行多后端测试、CLI 集成测试及演示。回归覆盖阈值、并列、IPv4/IPv6/UUID、树分支溢出、LRU、错误模型和保存恢复一致性。 |
| 可解释性 | [README](../README.md)说明路由、评分、掩码与边界。[评估记录](evaluation.md)给出数据出处、比较配置、性能范围及不足。 |
| 用户体验 | CLI 自带 `--help`，可读文件或标准输入。示例数据可直接运行，未知事件有明确 JSONL 表示。 |

## 演示步骤

```sh
moon build cmd/bridge --target js --release
node cmd/moondrain.cjs train --input examples/orders.log --model _build/orders.json
node cmd/moondrain.cjs match --input examples/next-release.log --model _build/orders.json
node cmd/moondrain.cjs inspect --model _build/orders.json
node --test cmd/cli.test.cjs
```

训练输出订单模板，计数 3。匹配的第一条记录带有模板 ID 1 和三个有序参数，第二条记录的 `event` 为 `null`。随后检查模型，计数仍为 3。集成测试还验证恢复训练及读取失败时旧模型文件仍可使用。

## 复核已发布的原生程序

在仓库根目录使用 Node.js 和下载好的原生程序运行以下检查。Windows 请替换为对应的 .exe 路径，macOS 请使用 ARM64 文件。版本参数应与下载的标签一致。

```sh
moon build cmd/bridge --target js --release
chmod +x ./moondrain-linux-x86_64
node tools/release-check.cjs ./moondrain-linux-x86_64 v0.11.0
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

