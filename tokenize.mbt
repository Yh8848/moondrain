///|
pub fn tokenize(line : String) -> Array[String] {
  let tokens = []
  let mut word = StringBuilder()
  let mut has_word = false
  for ch in line {
    if ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n' {
      if has_word {
        tokens.push(word.to_string())
        word = StringBuilder()
        has_word = false
      }
    } else {
      word.write_char(ch)
      has_word = true
    }
  }
  if has_word {
    tokens.push(word.to_string())
  }
  tokens
}
