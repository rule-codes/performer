extension Performer {
    /// What a score lays down: its notes in the order written, and which of them make each phrase.
    public struct Sheet: Hashable, Sendable {
        public var notes: [Note] = []
        /// Each phrase as the range of its notes in `notes`.
        public var phrases: [Range<Int>] = []

        public init() {}

        /// `notes` with no phrase.
        public init(_ notes: [Note]) { self.notes = notes }
    }
}
