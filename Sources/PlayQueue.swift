import Foundation

enum RepeatMode {
    case off, all, one
}

struct PlayQueue {
    private(set) var base: [String] = []
    private(set) var order: [String] = []
    private(set) var index = -1
    private(set) var queued = 0
    private(set) var isShuffled = false
    var repeatMode = RepeatMode.off

    var current: String? {
        order.indices.contains(index) ? order[index] : nil
    }

    var upcoming: [String] {
        index + 1 < order.count ? Array(order[(index + 1)...]) : []
    }

    mutating func set(_ ids: [String], start: Int) {
        guard ids.indices.contains(start) else { return }
        base = ids
        queued = 0
        if isShuffled {
            var rest = ids
            let first = rest.remove(at: start)
            order = [first] + rest.shuffled()
            index = 0
        } else {
            order = ids
            index = start
        }
    }

    mutating func advance(automatic: Bool) -> Bool {
        guard current != nil else { return false }
        if automatic && repeatMode == .one { return true }
        if index + 1 < order.count {
            index += 1
            queued = max(0, queued - 1)
            return true
        }
        guard repeatMode != .off else { return false }
        if isShuffled { order.shuffle() }
        index = 0
        queued = 0
        return true
    }

    mutating func goBack() -> Bool {
        guard index > 0 else { return false }
        index -= 1
        queued = 0
        return true
    }

    mutating func jump(toUpcoming offset: Int) -> Bool {
        let target = index + 1 + offset
        guard offset >= 0, order.indices.contains(target) else { return false }
        index = target
        queued = max(0, queued - offset - 1)
        return true
    }

    mutating func add(_ id: String) {
        guard current != nil else {
            set([id], start: 0)
            return
        }
        order.insert(id, at: index + 1 + queued)
        queued += 1
        base.append(id)
    }

    mutating func removeUpcoming(_ offset: Int) {
        let target = index + 1 + offset
        guard offset >= 0, order.indices.contains(target) else { return }
        let id = order.remove(at: target)
        if offset < queued { queued -= 1 }
        if let at = base.lastIndex(of: id) { base.remove(at: at) }
    }

    mutating func setShuffled(_ on: Bool) {
        guard on != isShuffled else { return }
        isShuffled = on
        queued = 0
        guard let now = current else { return }
        if on {
            var rest = base
            if let at = rest.firstIndex(of: now) { rest.remove(at: at) }
            order = [now] + rest.shuffled()
            index = 0
        } else {
            order = base
            index = base.firstIndex(of: now) ?? 0
        }
    }
}
