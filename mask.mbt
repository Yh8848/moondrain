///|
#derive(Eq, @json.ToJson, @json.FromJson)
priv enum Token {
  Literal(String)
  Number
  Decimal
  IPv4
  IPv6
  Uuid
  Any
  Custom(String)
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
  } else if is_decimal(word) {
    Decimal
  } else if is_uuid(word) {
    Uuid
  } else if is_ipv6(word) {
    IPv6
  } else if is_scientific(word) {
    Custom("scientific")
  } else if is_hex(word) {
    Custom("hex")
  } else if is_mac(word) {
    Custom("mac")
  } else if is_utc_timestamp(word) {
    Custom("timestamp")
  } else {
    Literal(word)
  }
}
