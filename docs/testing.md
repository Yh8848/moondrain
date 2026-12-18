# 测试与开发

```sh
moon fmt --check
moon test --target wasm-gc
moon test --target wasm
moon test --target js
moon test --target native
moon build cmd/bridge --target js --release
node --test cmd/cli.test.cjs
moon build cmd/moondrain --target native --release
node tools/native-smoke.cjs _build/native/release/build/cmd/moondrain/moondrain.exe
```

Native 编译需要平台 C 工具链，Windows 使用 MSVC。当前开发主机使用 GCC 时无法构建 MoonBit 的 Windows 运行时，可从通过 CI 的 Windows 原生产物运行端到端验证。

测试包含阈值和并列选择、掩码和字面通配符、模型恢复、旧模型升级、损坏路径、资源限制、只读状态一致性和容量淘汰。固定种子的审计测试覆盖 4 种容量各 2,000 次训练，每隔 37 次恢复模型并核对 ID、链表与快照。多个向量用例在同一个测试函数内执行，测试函数数与检查条件数不同。

## 属性测试和模型互通

树索引测试在四组深度、分支数和容量配置下执行 2,400 次固定种子训练，通过独立的线性扫描复核严格匹配。测试同时检查枝干清理、路径与模板 ID 一致性，以及恢复后继续训练和匹配是否一致。

CI 的模型互通测试让 Native 和 JS CLI 各自训练模型，再交换读取并续训，对比模板、淘汰状态、快照和解释输出。样例包括中文文件路径、网络掩码和容量淘汰。

```sh
node tools/model-interop.cjs _build/native/release/build/cmd/moondrain/moondrain.exe
```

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
