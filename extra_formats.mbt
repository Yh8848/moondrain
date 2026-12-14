///|
fn is_scientific(word : String) -> Bool {
  let parts = match word.split_once("e") {
    Some(parts) => Some(parts)
    None => word.split_once("E")
  }
  guard parts is Some((base, exponent)) else { return false }
  (is_integer(base.to_owned()) || is_decimal(base.to_owned())) &&
  is_integer(exponent.to_owned())
}

///|
fn is_hex(word : String) -> Bool {
  if word.length() <= 2 || (!word.has_prefix("0x") && !word.has_prefix("0X")) {
    return false
  }
  for ch in word[2:] {
    if !is_hex_digit(ch) {
      return false
    }
  }
  true
}

///|
fn is_mac(word : String) -> Bool {
  if word.length() != 17 {
    return false
  }
  let separator = word[2]
  if separator != ':' && separator != '-' {
    return false
  }
  for index in 0..<17 {
    if index % 3 == 2 {
      if word[index] != separator {
        return false
      }
    } else if !is_hex_digit(word[index].to_char().unwrap_or(' ')) {
      return false
    }
  }
  true
}

///|
fn digit_pair(word : String, index : Int32) -> Int32 {
  let a = word[index]
  let b = word[index + 1]
  if a < '0' || a > '9' || b < '0' || b > '9' {
    return -1
  }
  (a.to_int() - 48) * 10 + b.to_int() - 48
}

///|
// A deliberately bounded UTC timestamp grammar: YYYY-MM-DDTHH:MM:SSZ.
fn is_utc_timestamp(word : String) -> Bool {
  if word.length() != 20 ||
    word[4] != '-' ||
    word[7] != '-' ||
    word[10] != 'T' ||
    word[13] != ':' ||
    word[16] != ':' ||
    word[19] != 'Z' {
    return false
  }
  let century = digit_pair(word, 0)
  let year_part = digit_pair(word, 2)
  let month = digit_pair(word, 5)
  let day = digit_pair(word, 8)
  let hour = digit_pair(word, 11)
  let minute = digit_pair(word, 14)
  let second = digit_pair(word, 17)
  if century < 0 ||
    year_part < 0 ||
    month < 1 ||
    month > 12 ||
    day < 1 ||
    hour < 0 ||
    hour > 23 ||
    minute < 0 ||
    minute > 59 ||
    second < 0 ||
    second > 59 {
    return false
  }
  let year = century * 100 + year_part
  let leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
  let days = match month {
    2 => if leap { 29 } else { 28 }
    4 | 6 | 9 | 11 => 30
    _ => 31
  }
  day <= days
}
