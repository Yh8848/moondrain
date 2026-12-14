///|
fn is_hex_digit(ch : Char) -> Bool {
  (ch >= '0' && ch <= '9') ||
  (ch >= 'a' && ch <= 'f') ||
  (ch >= 'A' && ch <= 'F')
}

///|
fn is_decimal(word : String) -> Bool {
  guard word.split_once(".") is Some((whole, fraction)) else { return false }
  if !is_integer(whole.to_owned()) || fraction.is_empty() {
    return false
  }
  for ch in fraction {
    if ch < '0' || ch > '9' {
      return false
    }
  }
  true
}

///|
fn is_uuid(word : String) -> Bool {
  if word.length() != 36 {
    return false
  }
  let mut index = 0
  for ch in word {
    if index == 8 || index == 13 || index == 18 || index == 23 {
      if ch != '-' {
        return false
      }
    } else if !is_hex_digit(ch) {
      return false
    }
    index += 1
  }
  true
}

///|
fn hex_group_count(part : StringView) -> Int32 {
  if part.is_empty() {
    return 0
  }
  let mut groups = 0
  for group in part.split(":") {
    if group.is_empty() || group.length() > 4 {
      return -1
    }
    for ch in group {
      if !is_hex_digit(ch) {
        return -1
      }
    }
    groups += 1
  }
  groups
}

///|
fn is_ipv6(word : String) -> Bool {
  if !word.contains(":") {
    return false
  }
  if word.split_once("::") is Some((left, right)) {
    let a = hex_group_count(left)
    let b = hex_group_count(right)
    a >= 0 && b >= 0 && a + b < 8
  } else {
    hex_group_count(word[:]) == 8
  }
}
