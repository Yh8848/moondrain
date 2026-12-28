# API 与配置

完整签名由根目录的 pkg.generated.mbti 提供。Engine::new 返回 Option，配置不合法时为 None。

| 接口 | 行为 |
| --- | --- |
| Engine::learn | 学习并返回模板 ID、文本及计数 |
| Engine::learn_event | 学习并返回模板和原始参数 |
| Engine::observe | 只执行训练并返回是否成功，省去模板和参数结果构造 |
| Engine::contains | 只读判断是否匹配，省去参数结果构造 |
| Engine::update | 返回 created、updated 或 matched 事件，以及前一模板和被淘汰的 ID |
| Engine::match_line | 严格只读匹配，未命中返回 None |
| Engine::match_checked | 命中返回 Ok(Some(event))，有效未命中返回 Ok(None)，超限或分词为空分别返回 Err("input_limit") 和 Err("blank") |
| Engine::explain | 输出 token、候选、训练分数、严格约束数和实际匹配结果 |
| Engine::explain_detailed | 额外返回路由结果、实际前缀深度及每个被拒候选的首个 token 冲突 |
| Engine::summaries | 按频次降序、ID 升序返回模板 |
| Engine::stats | 返回训练量、创建量、淘汰量、活跃数和树节点数 |
| Engine::diff | 比较两个模型的去重后模板文本，忽略 ID 和次数 |
| Engine::snapshot / restore | 导出 JSON 或校验并恢复独立模型 |

参数的 index 是分词后零基位置，value 保留该 token 原文，kind 表示内置类型、通配变量或自定义规则名。自定义分隔符会影响分词位置。界面渲染中的 <*> 可能来自不同类型，diff 比较渲染文本时会折叠这些类型差异。

CLI 的 explain 保留原有 JSON 字段，并增加 reason、prefix_depth 和 conflicts。reason 可为 matched、token_conflict、no_length_group、no_prefix_candidate、input_limit 或 blank。conflicts 按候选 ID 排序，记录候选 ID、零基 token 位置、预期约束和实际内容。只有进入树候选集合且严格匹配失败的模板才会出现在 conflicts 中。CLI 会跳过空白行，库调用可返回 blank。

## Settings

```moonbit
let settings = {
  ..@moondrain.Settings::default(),
  protected_positions: [3],
  rules: [{ name: "request", prefix: "REQ-", suffix: "" }],
}
let engine = @moondrain.Engine::new(settings=settings).unwrap()
```

规则按数组顺序匹配完整 token。prefix 和 suffix 都匹配，且中间至少有一个字符时，产生具名类型。受保护位置先于规则处理，绕过掩码并禁止训练泛化。builtin_masks=false 可关闭内置掩码。规则和保护位置在构造时复制。

默认资源限额为 1,048,576 个字符串索引单位的行长、4,096 个 token 和 65,536 个索引单位的 token 长度。长度使用 MoonBit String.length 语义。超限返回 None，状态保持可复核。处理极大输入时，CLI 的读取缓冲也会占用进程内存。

CLI 用 --config examples/preprocessing.json 加载同一 Settings。配置按完整 JSON 对象提供，字段见示例。模型恢复使用保存的配置，--resume 禁止覆盖。

## 训练事件和规则命名

`Engine::update` 创建模板时返回 `created`，已有模板的字面量或参数类型发生泛化时返回 `updated`，仅累计命中次数时返回 `matched`。例如阈值为 0.5 时，依次训练 `svc 1 ok` 和 `svc 1.5 ok`，两次都显示 `svc <*> ok`。第二次参数从 `integer` 泛化到 `wildcard`，随后 `svc abc ok` 也能命中。可通过 `event.parameters` 查看当前约束。

自定义规则名区分大小写。所有配置都保留以下名称，防止用户字段与内置类型混用。

- `integer`、`decimal`、`ipv4`、`ipv6`、`uuid`、`wildcard`
- `scientific`、`hex`、`mac`、`timestamp`、`ipv4_endpoint`、`ipv6_endpoint`

旧配置若使用保留名，请将规则改为业务名称（如 `request_hex`），从原日志训练到新文件。旧模型可能已经合并不同来源的值，仅修改模板名称无法拆分历史计数。

## 模型格式与兼容

默认保存为版本 3。只要有一个字面量路由键长度超过 1,024 个 UTF-16 代码单元（包括开头的冒号），保存时自动使用版本 4。该版本在 path 中用单个冒号引用同位置 tokens 中的字面量，空串仍表示通配或溢出分支。恢复时重建路由键。淘汰最后一个超长路由后，下次保存可回到版本 3。

**升级顺序**　先将读模型的进程升级到 v0.11.0 或更新版本，再用新 CLI 续训。v0.10.0 读取版本 4 时会报版本不支持。需要回退时请提前保留原始模型备份。

保存时先计算含末尾换行的 UTF-8 快照大小，通过检查后在目标目录暂存，写入并刷新文件，再重命名替换。请确保磁盘有足够空间同时容纳旧模型和临时文件。强制终止可能留下 `模型名.moondrain-*` 文件或 `.moondrain-*` 目录。确认写入进程结束后，先用 `validate` 检查正式文件，再清理对应的临时文件。进程终止测试仅覆盖重命名前的窗口。断电后的目录项持久性取决于操作系统和文件系统。

恢复时按模型记录的版本、内置掩码开关和规则校验类型。端点类型要求 `mask_profile=2`，科学计数等扩展类型要求 `mask_profile=1` 或 `2`。受保护位置保留字面量，自定义类型必须有对应规则。结构校验可以发现配置与现存模板矛盾的情况。若两套配置产生的模板类型相同，校验无法判断配置是否被改动过。

版本 3 和 4 都包含 mask_profile。版本 2 在版本 1 的基础上增加 settings。加载版本 1 时恢复早期数字、IP 和 UUID 掩码，mask_profile 为 0。加载版本 2 时恢复 v0.2/v0.3 的内置掩码，mask_profile 为 1。新引擎默认使用 1，启用新增网络地址识别时指定 2。保存时记录实际 mask_profile。无法识别的版本、重复 ID、非法计数、路径与模板不一致或超分支限制的模型会返回错误。核心 restore 接受 JSON 值，文本解析与重复键检查由调用方负责。

两个 CLI 读写模型的上限为 64 MiB。恢复时核对活跃模板数、创建 ID、最新训练时间和计数。发生淘汰后，每个已淘汰模板至少占用一次历史训练记录。校验失败时可从备份复制到新文件，先执行 `validate`，再用 `train --resume` 续训。请为每个模型指定一个写入者。

Int64 训练时钟及 processed 在 JSON 中使用十进制字符串，以保持跨后端精度。模板 ID 和单模板 count 为 Int32。TrainingChange 的 evicted_id=0 表示该次未淘汰模板，previous_template 为空表示首次创建。


网络地址预处理针对日志中完整的单个 token。IPv6 混合文本按 RFC 4291 第 2.2 节验证地址组数，作用域文本参考 RFC 4007 第 11 节，接受范围见 README。方括号端点按主机和端口分别校验。[RFC 4291](https://www.rfc-editor.org/rfc/rfc4291.html#section-2.2) · [RFC 4007](https://www.rfc-editor.org/rfc/rfc4007.html#section-11)
