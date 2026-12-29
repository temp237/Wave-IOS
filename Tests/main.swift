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

let home = Subnet.hosts(address: 0x0A00_0017, mask: 0xFFFF_FF00)
check(home.count == 253 && home.first == "10.0.0.1" && home.last == "10.0.0.254" && !home.contains("10.0.0.23"), "looks at every other address on the Wi-Fi")
check(Subnet.hosts(address: 0x0A01_0217, mask: 0xFF00_0000).count == 253, "big networks are capped at the nearest 254")
check(Subnet.hosts(address: 0xC0A8_0105, mask: 0xFFFF_FFFF).isEmpty, "a network with no other devices is skipped")

func song(_ id: String, rev: String) -> Track {
    Track(id: id, title: id, artist: "", album: "", duration: 1, cover: "", ext: "mp3", rev: rev)
}
let songs = ["a": song("a", rev: "1"), "b": song("b", rev: "2"), "c": song("c", rev: "")]
let left = Track.missing(["a", "b", "b", "c", "gone"], from: songs, downloaded: ["a": "1"])
check(left.map(\.id) == ["b"], "downloads each missing song once and skips ones the PC can't find")
check(Track.missing(["a"], from: songs, downloaded: ["a": "old"]).count == 1, "changed songs download again")
