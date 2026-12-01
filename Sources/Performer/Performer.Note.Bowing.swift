extension Performer.Note {
    /// How a note is bowed after the one before it on its string: carried on in the same bow, or in a bow of its own.
    public enum Bowing: Sendable, Hashable {
        case slurred
        case separate
    }
}
