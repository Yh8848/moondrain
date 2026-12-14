///|
#derive(Eq, @json.ToJson, @json.FromJson)
priv enum Token {
  Literal(String)
  Number
  IPv4
  Any
}

///|
fn is_integer(word : String) -> Bool {
  let mut index = 0
  let mut digits = 0
  for ch in word {
    if ch >= '0' && ch <= '9' {
      digits += 1
    } else if index != 0 || (ch != '-' && ch != '+') {
      return false
    }
    index += 1
  }
  digits > 0
}

///|
fn mask(word : String) -> Token {
  if is_ipv4(word) {
    IPv4
  } else if is_integer(word) {
    Number
  } else {
    Literal(word)
  }
}
