extension Performer.Stop {
    /// What a stopping finger is there for.
    public enum Kind: Hashable, Sendable {
        /// It presses the string to the fingerboard for a note, then relaxes to end it.
        case pressed
        /// It stays away while an open string rings, then lies on it to end the note.
        case ending
        /// It lies on the string throughout, so a pluck gives a thump.
        case muting
    }
}
