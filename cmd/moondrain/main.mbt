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
    Some(text) =>
      @json.from_json(@json.parse(text)) catch {
        _ => raise Usage("invalid --" + key + ": " + text)
      }
    None => fallback
  }
}

///|
async fn output(value : Json) -> Unit {
  @stdio.stdout.text.write(value.stringify() + "\n")
}

///|
async fn check_model_size(path : String) -> Unit {
  if @fs.file_size(path) > 67108864L {
    raise Usage("model exceeds 64 MiB")
  }
}

///|
async fn load_model(path : String) -> @drain.Engine {
  check_model_size(path)
  @drain.Engine::restore(
    @json.parse(@fs.read_text(path), reject_duplicate_keys=true),
  )
}

///|
async fn run(args : Array[String]) -> Unit {
  if args.is_empty() || args[0] == "--help" {
    let help =
      #|Usage:
      #|  moondrain train --model FILE [--input FILE] [--resume | engine options]
      #|  moondrain analyze [--input FILE] [--top N] [engine options]
      #|  moondrain match|explain --model FILE [--input FILE]
      #|  moondrain inspect|export --model FILE [--top N]
      #|  moondrain validate|stats --model FILE
      #|  moondrain diff --model OLD --other NEW
      #|
      #|Input defaults to stdin. Use --input - for a pipe.
      #|Match and explain emit JSONL. For unknown lines match returns event=null
      #|and message holds the original line. Explain reports the matching reason.
      #|Train, analyze, inspect and export accept --format json|csv|table.
      #|Stats, validate and diff each emit a JSON object.
      #|
      #|Engine options for new models and analyze:
      #|  --threshold N     similarity in (0, 1] (default 0.7)
      #|  --depth N         prefix depth 0-16 (default 2)
      #|  --max-children N  branch limit (default 32)
      #|  --capacity N      active template limit (default 1024)
      #|  --mask-profile N  0 legacy, 1 default, 2 network endpoints
      #|  --config FILE     preprocessing JSON
      #|Resume uses the settings stored in the model. Use --top N with N >= 1.
      #|
    @stdio.stdout.text.write(help)
    return
  }
  if args[0] == "--version" {
    @stdio.stdout.text.write("moondrain 0.9.0\n")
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
      if index + 1 >= args.length() {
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
      Some(value) =>
        @json.from_json(@json.parse(value)) catch {
          _ => raise Usage("invalid --threshold: " + value)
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
            )
          None => @drain.Settings::default()
        },
      )
      is Some(engine) else {
      raise Usage(
        "invalid engine configuration (threshold: (0, 1], depth: 0-16, mask-profile: 0-2, capacity and max-children must be positive)",
      )
    }
    engine
  }
  let format = options.get("format").unwrap_or("json")
  if !["json", "csv", "table"].contains(format) {
    raise Usage("invalid --format")
  }
  if command == "diff" {
    guard options.get("other") is Some(path) else {
      raise Usage("--other is required")
    }
    let other = load_model(path)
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
      Some(path) if path != "-" => Some(@fs.open(path, mode=ReadOnly))
      _ => None
    }
    let mut line_number = 0
    defer (if file is Some(file) { file.close() })
    while true {
      let line = try {
        match file {
          Some(file) => file.text.read_line()
          None => @stdio.stdin.text.read_line()
        }
      } catch {
        @io.MalformedText =>
          raise Usage("line \{line_number + 1}: invalid UTF-8")
        error => raise error
      }
      guard line is Some(line) else { break }
      line_number += 1
      if line.trim(chars=" \t\r\n").is_empty() {
        continue
      }
      if command == "match" {
        match engine.match_checked(line) {
          Err(reason) => raise Usage("line \{line_number}: \{reason}")
          Ok(Some(event)) =>
            output({
              "line": line_number,
              "event": @json.ToJson::to_json(event),
            })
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
  }
  if command == "train" {
    // Exclusive creation prevents overwriting another writer's temporary file.
    let temporary = model + ".moondrain-" + @env.now().to_string()
    @fs.write_text(
      temporary,
      engine.snapshot().stringify() + "\n",
      create_mode=CreateNew,
      sync=Full,
    )
    errdefer @fs.remove(temporary, allow_missing=true)
    check_model_size(temporary)
    @fs.rename(temporary, model, replace=true)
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
