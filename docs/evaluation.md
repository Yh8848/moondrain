# 评估与复现

## 聚类质量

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
