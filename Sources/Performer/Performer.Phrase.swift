extension Performer {
    public struct Phrase<Content: Performer.Score>: Performer.Score {
        public var content: Content

        public init(@Performer.Builder _ content: () -> Content) { self.content = content() }
    }
}

extension Performer.Phrase {
    public var body: Self { self }

    public func lay(into sheet: inout Performer.Sheet) {
        let start = sheet.notes.endIndex
        content.lay(into: &sheet)
        if sheet.notes.endIndex > start { sheet.phrases.append(start..<sheet.notes.endIndex) }
    }
}

extension Performer.Phrase: Sendable where Content: Sendable {}

extension Performer.Phrase: Swift.Equatable where Content: Swift.Equatable {}
extension Performer.Phrase: Swift.Hashable where Content: Swift.Hashable {}
