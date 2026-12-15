///|
priv struct Links {
  mut previous : Int32?
  mut next : Int32?
}

///|
fn Engine::detach(self : Engine, id : Int32) -> Unit {
  guard self.lru.get(id) is Some(links) else { return }
  match links.previous {
    Some(previous) => self.lru[previous].next = links.next
    None => self.oldest = links.next
  }
  match links.next {
    Some(next) => self.lru[next].previous = links.previous
    None => self.newest = links.previous
  }
  self.lru.remove(id)
}

///|
fn Engine::refresh(self : Engine, id : Int32) -> Unit {
  if self.newest == Some(id) {
    return
  }
  self.detach(id)
  self.lru[id] = { previous: self.newest, next: None, }
  match self.newest {
    Some(previous) => self.lru[previous].next = Some(id)
    None => self.oldest = Some(id)
  }
  self.newest = Some(id)
}
