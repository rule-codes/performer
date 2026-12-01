extension Performer {
    /// A phrase: its notes are performed as one arch, slow to start, quickest past its first third, and slowing
    /// and softening to its end.
    public struct Phrase<Content: Performer.Score>: Performer.Score {
        public var content: Content

        public init(@Performer.Builder _ content: () -> Content) { self.content = content() }
    }
}

extension Performer.Phrase {
    public var body: Never { fatalError("a phrase lays its notes") }

    public func lay(into sheet: inout Performer.Sheet) {
        let start = sheet.notes.endIndex
        content.lay(into: &sheet)
        if sheet.notes.endIndex > start { sheet.phrases.append(start..<sheet.notes.endIndex) }
    }
}

extension Performer.Phrase: Sendable where Content: Sendable {}
