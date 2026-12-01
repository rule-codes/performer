extension Performer {
    /// Two pieces, one after the other in the sheet.
    public struct Pair<First: Performer.Score, Second: Performer.Score>: Performer.Score {
        public var first: First
        public var second: Second

        public init(first: First, second: Second) {
            self.first = first
            self.second = second
        }
    }
}

extension Performer.Pair {
    public var body: Never { fatalError("a pair lays its parts") }

    public func lay(into sheet: inout Performer.Sheet) {
        first.lay(into: &sheet)
        second.lay(into: &sheet)
    }
}

extension Performer.Pair: Sendable where First: Sendable, Second: Sendable {}
