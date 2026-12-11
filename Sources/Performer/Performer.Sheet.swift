extension Performer {
    public struct Sheet: Hashable, Sendable {
        public var notes: [Note] = []
        public var phrases: [Range<Int>] = []

        public init() {}

        public init(_ notes: [Note]) { self.notes = notes }
    }
}
