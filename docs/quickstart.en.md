# MoonDrain quickstart

MoonDrain learns templates from text logs as they arrive. It returns the original values of variable fields and can match incoming logs against a saved model. Download the native CLI for Linux x64, Windows x64, or macOS ARM64 from the [GitHub releases](https://github.com/Yh8848/moondrain/releases/latest).

## Run the demo

Run the commands from the repository root, where the sample logs are available. Replace `moondrain` with the path to the downloaded executable. On Linux and macOS, grant it execute permission with `chmod +x` before running it. For a source checkout with MoonBit and Node.js 24, first build the bridge with `moon build cmd/bridge --target js --release`, then replace `moondrain` with `node cmd/moondrain.cjs`.

```sh
moondrain train --input examples/orders.log --model orders.json
moondrain match --input examples/next-release.log --model orders.json
moondrain explain --input examples/next-release.log --model orders.json
moondrain inspect --model orders.json
```

Training produces one template, `User <*> completed order <*> in <*> ms`, with three observations. The first incoming line matches the template and includes three parameters. The second contains a payment timeout, so its `event` is `null`. The final inspection still reports three observations because matching and explanations are read-only.

Omit `--input` to read standard input. Use `train --model orders.json --resume` to continue learning from the saved model. Use `--format csv` or `--format table` with `inspect` to export template counts.

## Use the MoonBit library

```sh
moon add Yh8848/moondrain@0.11.0
```

Add `"Yh8848/moondrain"` to the importing package's `moon.pkg`. An engine can learn one event, then query it with a new log line.

```moonbit
let engine = @moondrain.Engine::new(capacity=1024).unwrap()
ignore(engine.learn_event("User 10 completed order 32 in 5 ms"))
let known = engine.match_line("User 20 completed order 53 in 8 ms")
```

The native CLI and JS adapter can exchange version 3 and 4 JSON models. Literal routing keys longer than 1,024 UTF-16 code units use version 4. Upgrade both readers before resuming training with long prefixes. Version 1 and 2 snapshots load with their historical masking behavior. For configuration, matching semantics, input limits, and test commands, see the [Chinese README](../README.md), [API guide](api.md), and [testing guide](testing.md).
