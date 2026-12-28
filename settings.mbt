///|
/// A named whole-token rule. Prefix and suffix must both match.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct MaskRule {
  name : String
  prefix : String
  suffix : String
}

///|
/// Serializable preprocessing controls. Protected positions bypass masking
/// and are never generalized. Limits reject an input before any state changes.
#derive(@json.ToJson, @json.FromJson)
pub(all) struct Settings {
  rules : Array[MaskRule]
  protected_positions : Array[Int32]
  delimiters : String
  max_line_length : Int32
  max_tokens : Int32
  max_token_length : Int32
  builtin_masks : Bool
}

///|
pub fn Settings::default() -> Settings {
  {
    rules: [],
    protected_positions: [],
    delimiters: "",
    max_line_length: 1048576,
    max_tokens: 4096,
    max_token_length: 65536,
    builtin_masks: true,
  }
}

///|
fn reserved_mask_name(name : String) -> Bool {
  match name {
    "integer"
    | "decimal"
    | "ipv4"
    | "ipv6"
    | "uuid"
    | "wildcard"
    | "scientific"
    | "hex"
    | "mac"
    | "timestamp"
    | "ipv4_endpoint"
    | "ipv6_endpoint" => true
    _ => false
  }
}

///|
fn Settings::valid(self : Settings) -> Bool {
  if self.max_line_length < 1 ||
    self.max_tokens < 1 ||
    self.max_token_length < 1 {
    return false
  }
  let names = Map([])
  for rule in self.rules {
    if rule.name.is_empty() ||
      reserved_mask_name(rule.name) ||
      (rule.prefix.is_empty() && rule.suffix.is_empty()) ||
      names.contains(rule.name) {
      return false
    }
    names[rule.name] = true
  }
  for position in self.protected_positions {
    if position < 0 || position >= self.max_tokens {
      return false
    }
  }
  true
}

///|
fn Engine::words(self : Engine, line : String) -> Array[String]? {
  if line.length() > self.settings.max_line_length {
    return None
  }
  if self.settings.delimiters.is_empty() {
    return self.checked_words(tokenize(line))
  }
  let normalized = StringBuilder()
  for ch in line {
    if self.settings.delimiters.contains(ch.to_string()) {
      normalized.write_char(' ')
    } else {
      normalized.write_char(ch)
    }
  }
  self.checked_words(tokenize(normalized.to_string()))
}

///|
fn Engine::checked_words(
  self : Engine,
  words : Array[String],
) -> Array[String]? {
  if words.length() > self.settings.max_tokens {
    return None
  }
  for word in words {
    if word.length() > self.settings.max_token_length {
      return None
    }
  }
  Some(words)
}

///|
fn Engine::masked(self : Engine, words : Array[String]) -> Array[Token] {
  words.mapi(fn(index, word) { self.mask_word(index, word) })
}

///|
fn Engine::mask_word(self : Engine, index : Int32, word : String) -> Token {
  if self.settings.protected_positions.contains(index) {
    return Literal(word)
  }
  for rule in self.settings.rules {
    if word.has_prefix(rule.prefix) &&
      word.has_suffix(rule.suffix) &&
      word.length() > rule.prefix.length() + rule.suffix.length() {
      return Custom(rule.name)
    }
  }
  if self.settings.builtin_masks {
    if self.mask_profile == 2 {
      mask_network(word)
    } else {
      let token = mask(word)
      if self.mask_profile == 0 && token is Custom(_) {
        Literal(word)
      } else {
        token
      }
    }
  } else {
    Literal(word)
  }
}
