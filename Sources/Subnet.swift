enum Subnet {
    static func hosts(address: UInt32, mask: UInt32) -> [String] {
        let mask = max(mask, 0xFFFF_FF00)
        let network = address & mask
        let last = network | ~mask
        guard last - network > 1 else { return [] }
        return ((network + 1)..<last).filter { $0 != address }.map(text)
    }

    static func text(_ address: UInt32) -> String {
        [24, 16, 8, 0].map { String((address >> UInt32($0)) & 255) }.joined(separator: ".")
    }
}
