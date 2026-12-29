func check(_ condition: Bool, _ name: String) {
    guard condition else { fatalError("FAILED: \(name)") }
    print("ok: \(name)")
}

var q = PlayQueue()
check(!q.advance(automatic: true) && !q.goBack() && q.current == nil, "empty queue does nothing")
q.set(["a", "b", "c"], start: 5)
check(q.current == nil, "bad start is ignored")
q.set(["a", "b", "c"], start: 1)
check(q.current == "b" && q.upcoming == ["c"], "starts at the picked song")
q.add("x")
q.add("y")
check(q.upcoming == ["x", "y", "c"], "queued songs play in the order they were added")
check(q.advance(automatic: false) && q.current == "x", "next plays the queued song")
q.add("z")
check(q.upcoming == ["y", "z", "c"], "queue order holds after next")
q.removeUpcoming(0)
check(q.upcoming == ["z", "c"], "removes an upcoming song")
check(q.jump(toUpcoming: 1) && q.current == "c", "jumps ahead")
check(!q.jump(toUpcoming: 0), "can't jump past the end")
check(!q.advance(automatic: true), "stops at the end")
q.repeatMode = .all
check(q.advance(automatic: true) && q.current == "a", "repeat all starts over")
q.repeatMode = .one
check(q.advance(automatic: true) && q.current == "a", "repeat one stays")
check(q.advance(automatic: false) && q.current == "b", "next leaves repeat one")
q.set(["a", "b", "c", "d"], start: 2)
q.setShuffled(true)
check(q.current == "c" && q.order.sorted() == ["a", "b", "c", "d"], "shuffle keeps the song and loses none")
q.setShuffled(false)
check(q.current == "c" && q.upcoming == ["d"], "unshuffle restores the order")
