# 测试与开发

历史兼容用例见 `network_wbtest.mbt`。从 `v0.1.0` 标签的干净源码运行 `moon build cmd/bridge --target js --release`，在仓库根目录用 Node.js 执行以下脚本，得到版本 1 固定样本。当前库载入它后核对旧版十六进制字面量和续训计数。

```js
const bridge = require('./_build/js/release/build/cmd/bridge/bridge.js');
const engine = bridge.create(0.7, 2, 32, 32);
for (const line of ['value 0xff ready', 'invoice 123 paid', 'invoice 456 paid']) {
  bridge.learn(engine, line);
}
console.log(bridge.snapshot(engine));
```

```sh
moon fmt --check
moon check --target all --deny-warn
moon test --target all --release
moon test --target wasm-gc
moon test --target wasm
moon test --target js
moon test --target native
moon build cmd/bridge --target js --release
node --test cmd/cli.test.cjs
moon build cmd/moondrain --target native --release
node tools/native-smoke.cjs _build/native/release/build/cmd/moondrain/moondrain.exe
```

Native 编译需要平台 C 工具链，Windows 使用 MSVC。请在 Visual Studio 开发者命令行中运行 Native 测试，或下载 Windows 原生程序按[发布验证步骤](acceptance.md#复核已发布的原生程序)复测。

测试包含阈值和并列选择、掩码和字面通配符、模型恢复、旧模型升级、损坏路径、资源限制、只读状态一致性和容量淘汰。固定种子的审计测试覆盖 4 种容量各 2,000 次训练，每隔 37 次恢复模型并核对 ID、链表与快照。多个向量用例在同一个测试函数内执行，测试函数数与检查条件数不同。

## 属性测试和模型互通

树索引测试在四组深度、分支数和容量配置下执行 2,400 次固定种子训练，通过独立的线性扫描复核严格匹配。测试同时检查枝干清理、路径与模板 ID 一致性，以及恢复后继续训练和匹配是否一致。

CI 的模型互通测试让 Native 和 JS CLI 各自训练模型，再交换读取并续训，对比模板、淘汰状态、快照和解释输出。样例包括中文文件路径、网络掩码和容量淘汰。

```sh
node tools/model-interop.cjs _build/native/release/build/cmd/moondrain/moondrain.exe
node tools/recovery.cjs _build/native/release/build/cmd/moondrain/moondrain.exe
node --expose-gc tools/retention.cjs
```

recovery.cjs 向两个 CLI 分别提交截断文件、非法 UTF-8、重复键、未知版本、模板缺失和时钟异常的模型。每次校验和续训均应失败，模型文件字节保持一致。脚本随后还原备份并检查续训计数。

固定种子 0x19ab2026 产生 2,048 条含中文、网络地址和不同空白符的日志。分别训练前半段，交换模型续训后与连续训练的快照对照。再逐条比较末尾 256 条日志的匹配和解释结果。修改随机输入时保留种子以便重现差异。

CLI 测试直接提取 README 快速开始中的两条 Node.js 命令，在临时目录保存模型。三个系统上的原生构建使用 release-check.cjs 核对同一批示例的模板、参数、未知消息和续训结果。

## 覆盖率

```sh
moon coverage clean
moon test --target wasm-gc --enable-coverage
moon coverage report -f full_summary -p Yh8848/moondrain
```

代码变更后需清理旧覆盖数据，避免覆盖点计数不一致。报告统计编译器覆盖点，核心库与 CLI 的端到端测试分别复核。CI 在 Linux、Windows 和 macOS 上运行核心后端测试及原生 CLI 冒烟测试，平台结论以对应运行记录为准。

## 维护

新增功能先明确公开行为和错误边界，修复缺陷附上可复现的回归输入。格式化后运行受影响测试，变更 JSON 模型时同时验证旧版本恢复。评估工具的 Python 依赖为 drain3==0.9.11，正常库调用和原生 CLI 独立于 Python。

## 地址对照测试

Python 标准库 ipaddress 生成 384 组合法与非法地址输入，核对 MoonBit 输出的参数类型和原始值。另有真实 v0.3 模型固定样本，用于校验恢复后的预处理语义。

```sh
moon build cmd/bridge --target js --release
python tools/network-oracle.py | node tools/network-oracle.cjs
```
