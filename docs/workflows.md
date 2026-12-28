# 用 MoonDrain 排查一次服务升级

在[在线实验室](https://yh8848.github.io/moondrain/)选择订单服务升级，查看匹配明细，再切换到模板统计核对计数。选择结账状态码示例，取消保留状态码后重新分析，观察模板数量从 3 变为 1。示例配置还会识别 `REQ-` 请求号并按等号分词。每次运行从历史输入重新学习，新版本日志只用于匹配。导出的 JSON 包含新日志原文和参数。

本地预览需要 MoonBit、Node.js 24 和 Python 3。在仓库根目录执行以下命令并打开 http://127.0.0.1:8080/ 。

```sh
moon build cmd/bridge --target js --release
node tools/build-demo.cjs
node --test tools/demo.test.mjs
python -m http.server 8080 --bind 127.0.0.1 --directory _build/site
```

## 命令行复现

在仓库根目录执行下列命令。将下载的原生程序放入 PATH，命名为 `moondrain`。使用 Node.js 时先执行 `moon build cmd/bridge --target js --release`，再将命令开头的 `moondrain` 换成 `node cmd/moondrain.cjs`。示例使用合成日志，模型写入当前目录的 `orders-demo.json`，请使用空闲文件名。

## 1. 哪种故障最频繁

值班时先抽取六条结账请求，用默认配置看汇总，再用配置文件保留状态码。

```sh
moondrain analyze --input examples/checkout.log --format table
moondrain analyze --input examples/checkout.log --config examples/preprocessing.json --format table --top 2
```

默认配置将状态码和耗时都当作数字参数，六条记录归入一个模板。第二条命令会得到以下前两名。

```text
ID	COUNT	TEMPLATE
2	3	checkout request <*> 503 took <*> ms
1	2	checkout request <*> 200 took <*> ms
```

503 占 3/6。还有一次 504 被 `--top 2` 隐藏，去掉排名限制可查到。配置中的 `protected_positions: [3]` 保护从零计数的第 4 个字段，`REQ-` 规则将不同请求号合并。提高相似度阈值也无法区分已被同一掩码替换的状态码。调整日志字段顺序后，重新核对保护位置。

## 2. 升级后出现了哪些新消息

用旧版本订单训练，校验模型，再只读检查升级后的两条日志。

```sh
moondrain train --input examples/orders.log --model orders-demo.json
moondrain validate --model orders-demo.json
moondrain match --input examples/next-release.log --model orders-demo.json
moondrain explain --input examples/next-release.log --model orders-demo.json
moondrain inspect --model orders-demo.json
```

第一行命中 ID 1。第二行的 `event` 为 `null`，可用 `message` 找到支付网关超时原文。对照同一行的解释，`no_length_group` 表示模型里没有与这条消息长度相同的模板。原订单有 8 个 token，超时消息有 6 个。检查模型可见原订单计数仍为 3。

未知事件只表明当前模型没有匹配项。结合网关监控和发布记录确认故障，再决定是否将新消息加入下一轮训练。批量处理时先检查退出码，输入超限可能使输出只覆盖部分文件。

## 3. 怎样把历史订单导入分析工具

沿用上一步的模型，对订单文件逐行匹配，再导出模板频次。

```sh
moondrain match --model orders-demo.json --input examples/orders.log
moondrain export --model orders-demo.json --format csv
```

将第一条命令的 JSONL 按行读取。第一个订单的 `line` 为 1，`event.cluster.id` 为 1，`event.parameters` 中下标 1、4、6 对应用户 1024、订单 8301、耗时 125 毫秒。统计时按模型版本和模板 ID 分组。每行的 `event.cluster.count` 都是训练时累计的 3，直接相加会错误地得到 9。对本次输入计数需按命中行数计算。

CSV 只有一条统计记录，计数为 3。需要逐行追踪原始参数时保留 JSONL。先训练再匹配只覆盖最终模型中的活跃模板，发生淘汰时可使用库的 `learn_event` 在训练当下保留归属。

## 运行出错时

| 现象 | 处理方式 |
| --- | --- |
| `input_limit` 和行号 | 对该行运行 `explain`，检查模型中行长、token 数和单 token 长度上限。调整配置后重新训练。 |
| `invalid UTF-8` | 按行号核对源文件编码，转换为 UTF-8 后重试。 |
| `--resume` 与新配置冲突 | 续训沿用模型设置。如需比较配置，用另一文件名训练，再用 `diff` 核对模板文本。 |
| `model exceeds 64 MiB` | 续训超限后用 `validate` 检查旧模型，按服务分开训练或降低容量重新训练。 |
| `stats` 显示 `evicted` 持续增加 | 检查是否把请求 ID 当作常量、是否混入了多种来源。按需设置掩码、分开建模或提高容量。 |
