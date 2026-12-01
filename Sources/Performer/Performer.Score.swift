extension Performer {
    /// A piece of music as written, made of other pieces as its `body`: phrases of notes, each note with its time,
    /// pitch, length and touch. Each piece lays itself into a `Sheet`, which the rules then perform.
    ///
    /// A piece made of others leaves `lay(into:)` alone and lays its body; a note, which is made of nothing, has
    /// `Never` as its body and lays itself.
    public protocol Score {
        associatedtype Body: Performer.Score
        @Performer.Builder var body: Body { get }
        /// Lays this piece into `sheet`.
        func lay(into sheet: inout Performer.Sheet)
    }
}

extension Performer.Score {
    public func lay(into sheet: inout Performer.Sheet) { body.lay(into: &sheet) }

    /// The piece laid into an empty sheet.
    public var sheet: Performer.Sheet {
        var sheet = Performer.Sheet()
        lay(into: &sheet)
        return sheet
    }
}

extension Never: Performer.Score {
    public var body: Never { fatalError("a piece with no body has none to read") }
    public func lay(into sheet: inout Performer.Sheet) {}
}
