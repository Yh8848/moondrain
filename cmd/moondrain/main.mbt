///|
suberror UsageError {
  Usage(String)
}

///|
fn int_option(
  options : Map[String, String],
  key : String,
  fallback : Int32,
) -> Int32 raise {
  match options.get(key) {
    Some(text) => {
      if (text.length() > 1 && text.has_prefix("0")) ||
        !text.iter().all(fn(ch) { ch >= '0' && ch <= '9' }) {
        raise Usage("invalid --" + key + ": " + text)
      }
      @json.from_json(@json.parse(text)) catch {
        _ => raise Usage("invalid --" + key + ": " + text)
      }
    }
    None => fallback
  }
}

///|
async fn output(value : Json) -> Unit {
  @stdio.stdout.text.write(value.stringify() + "\n")
}

///|
fn check_model_size(size : Int64) -> Unit raise {
  if size > 67108864L {
    raise Usage("model exceeds 64 MiB")
  }
}

///|
async fn load_model(path : String) -> @drain.Engine {
  let size = @fs.file_size(path) catch {
    _ => raise Usage("cannot read model file: " + path)
  }
  check_model_size(size)
  let text = @fs.read_text(path) catch {
    _ => raise Usage("cannot read model file: " + path)
  }
  @drain.Engine::restore(@json.parse(text, reject_duplicate_keys=true)) catch {
    _ => raise Usage("invalid or unsupported model: " + path)
  }
}

///|
// Split before decoding so CR-only lines and invalid UTF-8 have the same
// physical line numbers across files, pipes and chunk boundaries.
async fn read_logs(
  reader : &@io.BinaryReader,
  command : String,
  engine : @drain.Engine,
  source : String,
) -> Unit {
  let pending = @buffer.Buffer()
  let mut line_number = 0
  let mut after_cr = false
  while true {
    let part = reader.read() catch {
      _ => raise Usage("cannot read --input: " + source)
    }
    guard part is Some(chunk) else { break }
    let mut start = 0
    for i, byte in chunk {
      let skip_lf = after_cr && byte == b'\n'
      after_cr = byte == b'\r'
      if after_cr || byte == b'\n' {
        if !skip_lf {
          pending.write_bytesview(chunk[start:i])
          line_number += 1
          process_line(engine, command, pending.to_bytes(), line_number)
          pending.reset()
        }
        start = i + 1
      }
    }
    pending.write_bytesview(chunk[start:])
  }
  if !pending.is_empty() {
    process_line(engine, command, pending.to_bytes(), line_number + 1)
  }
}

///|
async fn process_line(
  engine : @drain.Engine,
  command : String,
  bytes : Bytes,
  line_number : Int32,
) -> Unit {
  let line = @utf8.decode(bytes, ignore_bom=line_number == 1) catch {
    _ => raise Usage("line \{line_number}: invalid UTF-8")
  }
  if line.trim(chars=" \t\r\n").is_empty() {
    return
  }
  if command == "match" {
    match engine.match_checked(line) {
      Err(reason) => raise Usage("line \{line_number}: \{reason}")
      Ok(Some(event)) =>
        output({ "line": line_number, "event": @json.ToJson::to_json(event) })
      Ok(None) =>
        output({ "line": line_number, "event": @json.null, "message": line })
    }
  } else if command == "explain" {
    output(@json.ToJson::to_json(engine.explain_detailed(line)))
  } else {
    guard engine.observe(line) else {
      let reason = match engine.explain_detailed(line).reason {
        "input_limit" => "input_limit"
        "blank" => "blank"
        _ => "engine counters exhausted"
      }
      raise Usage("line \{line_number}: \{reason}")
    }
  }
}

///|
async fn run(args : Array[String]) -> Unit {
  if args.is_empty() ||
    args[0] == "--help" ||
    (args.length() == 2 && args[1] == "--help") {
    let help =
      #|Usage:
      #|  moondrain train --model FILE [--input FILE] [--resume | engine options]
      #|  moondrain analyze [--input FILE] [--top N] [engine options]
      #|  moondrain match|explain --model FILE [--input FILE]
      #|  moondrain inspect|export --model FILE [--top N]
      #|  moondrain validate|stats --model FILE
      #|  moondrain diff --model OLD --other NEW
      #|
      #|Use --option VALUE once per option. Log input accepts LF, CRLF, CR and a leading UTF-8 BOM.
      #|Input defaults to stdin. Use --input - for a pipe.
      #|Match and explain emit JSONL. For unknown lines match returns event=null
      #|and message holds the original line. Explain reports the matching reason.
      #|Train, analyze, inspect and export accept --format json|csv|table.
      #|Stats, validate and diff each emit a JSON object.
      #|
      #|Engine options for new models and analyze:
      #|  --threshold N     similarity in (0, 1] (default 0.7)
      #|  --depth N         prefix depth 0-16 (default 2)
      #|  --max-children N  branch limit including one wildcard slot (default 32)
      #|  --capacity N      active template limit (default 1024)
      #|  --mask-profile N  0 legacy, 1 default, 2 network endpoints
      #|  --config FILE     preprocessing JSON
      #|Resume uses the settings stored in the model. Use --top N with N >= 1.
      #|
    @stdio.stdout.text.write(help)
    return
  }
  if args.length() == 1 && args[0] == "--version" {
    @stdio.stdout.text.write("moondrain 0.12.0\n")
    return
  }
  let command = args[0]
  let accepted = match command {
    "train" =>
      [
        "input", "model", "resume", "threshold", "depth", "capacity", "max-children",
        "format", "config", "mask-profile",
      ]
    "analyze" =>
      [
        "input", "top", "threshold", "depth", "capacity", "max-children", "config",
        "format", "mask-profile",
      ]
    "match" | "explain" => ["input", "model"]
    "inspect" | "export" => ["model", "top", "format"]
    "validate" => ["model"]
    "stats" => ["model"]
    "diff" => ["model", "other"]
    _ => raise Usage("unknown command: " + command)
  }
  let options : Map[String, String] = Map([])
  let mut index = 1
  while index < args.length() {
    let flag = args[index]
    guard flag.has_prefix("--") else { raise Usage("expected --option") }
    let key = flag[2:].to_owned()
    if !accepted.contains(key) || options.contains(key) {
      raise Usage("unknown or repeated option: " + flag)
    }
    if key == "resume" {
      options[key] = "true"
      index += 1
    } else {
      if index + 1 >= args.length() ||
        args[index + 1].is_empty() ||
        args[index + 1].has_prefix("--") {
        raise Usage("missing value: " + flag)
      }
      options[key] = args[index + 1]
      index += 2
    }
  }
  let model = options.get("model").unwrap_or("")
  if command != "analyze" && model == "" {
    raise Usage("--model is required")
  }
  let top = int_option(options, "top", 2147483647)
  if top < 1 {
    raise Usage("--top must be positive")
  }
  if command == "diff" && !options.contains("other") {
    raise Usage("--other is required")
  }
  let format = options.get("format").unwrap_or("json")
  if !["json", "csv", "table"].contains(format) {
    raise Usage("invalid --format")
  }
  let engine = if command == "diff" ||
    command == "stats" ||
    command == "match" ||
    command == "explain" ||
    command == "inspect" ||
    command == "export" ||
    command == "validate" ||
    options.contains("resume") {
    if options.contains("resume") {
      for
        key in [
          "threshold", "depth", "capacity", "max-children", "config", "mask-profile",
        ] {
        if options.contains(key) {
          raise Usage("--resume uses saved settings")
        }
      }
    }
    load_model(model)
  } else {
    let threshold = match options.get("threshold") {
      Some(value) => {
        if value.trim() != value {
          raise Usage("invalid --threshold: " + value)
        }
        @json.from_json(@json.parse(value)) catch {
          _ => raise Usage("invalid --threshold: " + value)
        }
      }
      None => 0.7
    }
    if !(threshold > 0.0 && threshold <= 1.0) {
      raise Usage("--threshold must be in (0, 1]")
    }
    guard @drain.Engine::new(
        threshold~,
        depth=int_option(options, "depth", 2),
        capacity=int_option(options, "capacity", 1024),
        max_children=int_option(options, "max-children", 32),
        mask_profile=int_option(options, "mask-profile", 1),
        settings=match options.get("config") {
          Some(path) =>
            @json.from_json(
              @json.parse(@fs.read_text(path), reject_duplicate_keys=true),
            ) catch {
              _ => raise Usage("invalid or unreadable --config: " + path)
            }
          None => @drain.Settings::default()
        },
      )
      is Some(engine) else {
      if options.get("config") is Some(path) {
        raise Usage("invalid or unreadable --config: " + path)
      }
      raise Usage(
        "invalid engine configuration (threshold: (0, 1], depth: 0-16, mask-profile: 0-2, capacity and max-children must be positive)",
      )
    }
    engine
  }
  if command == "diff" {
    let other = load_model(options["other"])
    output(@json.ToJson::to_json(engine.diff(other)))
    return
  }
  if command == "stats" {
    output(@json.ToJson::to_json(engine.stats()))
    return
  }
  if command == "train" ||
    command == "analyze" ||
    command == "match" ||
    command == "explain" {
    let file = match options.get("input") {
      Some(path) if path != "-" =>
        Some(@fs.open(path, mode=ReadOnly)) catch {
          _ => raise Usage("cannot read --input: " + path)
        }
      _ => None
    }
    defer (if file is Some(file) { file.close() })
    match file {
      Some(file) => read_logs(file, command, engine, options["input"])
      None => read_logs(@stdio.stdin, command, engine, "-")
    }
  }
  if command == "train" {
    // Exclusive creation prevents overwriting another writer's temporary file.
    let temporary = model + ".moondrain-" + @env.now().to_string()
    let bytes = @utf8.encode(engine.snapshot().stringify() + "\n")
    check_model_size(bytes.length().to_int64())
    let writer = @fs.open(
      temporary,
      mode=WriteOnly,
      create_mode=CreateNew,
      permission=0o600,
      sync=Full,
    ) catch {
      _ => raise Usage("cannot save --model: " + model)
    }
    errdefer @fs.remove(temporary, allow_missing=true)
    {
      defer writer.close()
      writer.write(bytes) catch {
        _ => raise Usage("cannot save --model: " + model)
      }
    }
    @fs.rename(temporary, model, replace=true) catch {
      _ => raise Usage("cannot save --model: " + model)
    }
  }
  if command == "validate" {
    output({ "valid": true })
  } else if command != "match" && command != "explain" {
    @stdio.stdout.text.write(engine.render(format, top~).unwrap() + "\n")
  }
}

///|
async fn main {
  run(@env.args()[1:].to_owned()) catch {
    error => {
      let detail = match error {
        Usage(message) => message
        @drain.InvalidModel(message) => "invalid model: " + message
        @drain.UnsupportedVersion(version) =>
          "unsupported model version \{version}"
        _ => error.to_string()
      }
      @stdio.stderr.text.write("moondrain: " + detail + "\n")
      @env.exit(1)
    }
  }
}
