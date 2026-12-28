import Foundation

/// Windows that explain or offer something come once. They come again only when what they are about has changed (another
/// Wine, another set of options), never just because the player pressed Game Start or the game crashed again.
/// It counts as shown the moment it is on the screen, whichever button closes it: before, only "start anyway" counted, so
/// people who pressed Close or opened the settings from it got the same window at every Game Start.
enum AskOnce {
    private static func key(_ id: String) -> String { "asked." + id }
    static func isNew(_ id: String, _ about: String = "") -> Bool { UserDefaults.standard.string(forKey: key(id)) != about }
    static func mark(_ id: String, _ about: String = "") { UserDefaults.standard.set(about, forKey: key(id)) }
    /// True the first time only, and remembers it.
    static func first(_ id: String, _ about: String = "") -> Bool {
        guard isNew(id, about) else { return false }
        mark(id, about); return true
    }
    /// It was fixed: tell again if it ever comes back.
    static func forget(_ id: String) { UserDefaults.standard.removeObject(forKey: key(id)) }
}
