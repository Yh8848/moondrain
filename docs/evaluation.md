# 评估与复现

## v0.1.0 聚类质量基线

使用 LogHub 2k 的已标注样本，按记录顺序读取其中的 `Content` 和 `EventId`。数据由 [LogHub](https://github.com/logpai/loghub) 提供，脚本从 [LogParser 的固定提交](https://github.com/logpai/logparser/tree/d9d4180784cde9afef990eeeb458591011933f9b/data/loghub_2k) 获取 CSV。数据未收录进仓库。

两个引擎使用 0.70 阈值、两层前缀、32 个子分支上限与 1024 个模板上限。Drain3 固定为 0.9.11，启用其数字路由；MoonDrain 使用内置掩码及自身的路由与并列处理规则。公开数据比较的是共同参数下各自的行为。另有一组不含掩码字段的固定日志验证两者归属关系一致。

| 数据集 | 行数 | MoonDrain 分组准确率 | Drain3 分组准确率 | MoonDrain Pair F1 | Drain3 Pair F1 |
| --- | ---: | ---: | ---: | ---: | ---: |
| HDFS | 2,000 | 0.5825 | 0.2810 | 0.7867 | 0.6714 |
| Hadoop | 2,000 | 0.8380 | 0.8765 | 0.9951 | 0.9967 |
| BGL | 2,000 | 0.4610 | 0.4610 | 0.1582 | 0.1429 |
| Spark | 2,000 | 0.8495 | 0.5450 | 0.9839 | 0.7838 |
| Zookeeper | 2,000 | 0.9860 | 0.9870 | 0.9998 | 0.9998 |

分组准确率按成员完全一致的簇计入正确行。Pair F1 衡量日志对是否被归在同一组，忽略两个引擎的模板 ID 差异。结果来自固定样本和单一配置。BGL 的 MoonDrain Pair Precision 为 0.9988，Pair Recall 为 0.0859，主要偏差为同类日志被拆分。Hadoop 的分组准确率低于 Drain3。实际使用可用小批已知日志检查过度合并和拆分后再调阈值或前缀深度。

```sh
moon build cmd/bridge --target js --release
python -m pip install drain3==0.9.11
python tools/evaluate.py
```

## 吞吐量与容量

环境为 Windows、AMD Ryzen 7 8845H、Node.js 24.21.0、MoonBit 0.1.20261126，使用 JavaScript release 构建。吞吐量包含生成输入与序列化逐条学习结果，文件 I/O 由 CLI 集成测试单独覆盖。峰值 RSS 为整个 Node.js 进程的系统统计。

- 100 万条订单日志，三次独立运行分别为 306,486、261,014 和 294,866 条/秒。RSS 为 129,024–129,900 KiB，活跃模板数为 1。
- 10 万条高基数日志，阈值为 1、容量为 128，实测 96,152 条/秒，峰值 RSS 225,332 KiB，结束时活跃模板数为 128。容量约束的是活跃模板和索引，进程 RSS 还受 JavaScript 运行时与临时对象影响。

```sh
node tools/evaluate.cjs --benchmark
node tools/evaluate.cjs --churn
```

## v0.2.0 扩展评估

沿用固定数据提交和相同公共参数，十组数据各 2,000 行，合计 20,000 行。新增掩码后重新测量，结果如下。脚本同时输出每份解码后 CSV 文本的 SHA-256。

| 数据集 | MoonDrain 分组准确率 | Drain3 分组准确率 | MoonDrain Pair F1 | Drain3 Pair F1 |
| --- | ---: | ---: | ---: | ---: |
| HDFS | 0.5825 | 0.2810 | 0.7867 | 0.6714 |
| Hadoop | 0.8380 | 0.8765 | 0.9951 | 0.9967 |
| BGL | 0.5175 | 0.4610 | 0.1793 | 0.1429 |
| Spark | 0.8495 | 0.5450 | 0.9839 | 0.7838 |
| Zookeeper | 0.9885 | 0.9870 | 0.9998 | 0.9998 |
| Linux | 0.2365 | 0.2355 | 0.8562 | 0.3955 |
| Apache | 0.9840 | 1.0000 | 0.9996 | 1.0000 |
| OpenStack | 0.7325 | 0.3515 | 0.9927 | 0.7571 |
| OpenSSH | 0.9945 | 0.6770 | 1.0000 | 0.9791 |
| HPC | 0.6845 | 0.6845 | 0.8677 | 0.8657 |

100 组固定合成场景也比较了逐条归属，结果一致。它们覆盖重复、非数字变量变化和低分候选拆分，未宣称覆盖 Drain3 的所有行为。

### BGL 参数选择

tools/tune_bgl.py 在前 1,000 行上搜索 depth={0,1,2} 和 threshold={0.4,0.5,0.7}，仅用这些行的分组准确率选择参数。所选 depth=2、threshold=0.4，在独立的后 1,000 行上重新学习和评估。

| 后 1,000 行 | 分组准确率 | Pair Precision | Pair Recall | Pair F1 |
| --- | ---: | ---: | ---: | ---: |
| 默认配置 | 0.6580 | 0.9997 | 0.4460 | 0.6168 |
| 前半部分选择的配置 | 0.7720 | 0.9989 | 0.7776 | 0.8745 |

默认配置仍维持阈值 0.7。调参结果属于固定数据切分的证据，其他来源应再次验证误合并。

```sh
python tools/tune_bgl.py
```

### 千万条稳定性测试

同一硬件与运行时，v0.2.0 开发版处理 10,000,000 条订单日志，耗时 59.383 秒，约 168,400 条/秒，进程峰值 RSS 256,140 KiB，活跃模板数保持为 1。与 v0.1.0 百万条基准的规模和预处理功能不同，分别保留结果。

```sh
node tools/evaluate.cjs --long
```

## v0.8.0 逐条对照与误差分析

用固定 Drain3 版本对照 106 个合成场景的 525 个训练步骤。每步核对归组、该时刻的模板和累计计数，ID 按首次出现顺序归一化。场景包含模板泛化、长度分组、前缀隔离、空白和中文。差分失败会输出场景、步号、输入和双方结果。合成对照已进入 Linux CI，无需下载日志数据。

十组公开日志共 20,000 行，默认配置下的指标与前次测量一致。机器可读结果包含归组精度、Pair F1、误合并与误拆分对数。每份 CSV 的 SHA-256 按 UTF-8 文本计算，换行统一为 LF。[v0.8.0 评估结果](evaluation-v08.jsonl)

BGL 的后 1,000 行中，前半部分选择的阈值使 Pair F1 从 0.6168 提升到 0.8745。误拆分从 24,152 对降到 9,694 对，误合并从 6 对增至 38 对。这个结果说明同一数据集上的参数取舍，其他日志源仍需独立验证。

```sh
moon build cmd/bridge --target js --release
python -m pip install -r tools/requirements-eval.txt
python tools/evaluate.py --synthetic-only
python tools/evaluate.py
python tools/tune_bgl.py
```
