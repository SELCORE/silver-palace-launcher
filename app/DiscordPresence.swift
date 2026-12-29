import Foundation

/// "Playing Silver Palace" on Discord. Discord looks for games itself, but can't see one that Wine runs, so a copy of
/// app/spdiscord.m runs next to the game under a file name from Discord's list (it says there how that works).
/// The launcher never talks to Discord. test/discord-presence.sh tries this with fake games.
final class DiscordPresence: @unchecked Sendable {   // everything that changes is only touched on `queue`
    static let enabledKey = "discordPresence"
    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }
    /// Not one of the SilverPalaceClient names from the list: silverctl and the app would take it for the game
    static let fileName = "silverpalace.exe"
    static let shared = DiscordPresence(
        program: Bundle.main.resourceURL?.appendingPathComponent("spdiscord"),
        folder: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "silverpalace-launcher").appendingPathComponent("discord"))

    private let program: URL?, copy: URL, lookAgainAfter: TimeInterval
    private let queue = DispatchQueue(label: "discord-presence", qos: .utility)
    private var running: Process?
    private var lastLook = Date.distantPast

    init(program: URL?, folder: URL, lookAgainAfter: TimeInterval = 30) {
        self.program = program; self.lookAgainAfter = lookAgainAfter
        copy = folder.appendingPathComponent(Self.fileName)
    }

    /// Called with every status update, so it does nothing while the copy runs, and otherwise looks for the game only
    /// every `lookAgainAfter`. After the game the copy ends by itself, also when the launcher is long closed.
    func update(playing: Bool, enabled: Bool, game: @escaping @Sendable () -> pid_t?) {
        queue.async { [self] in
            guard enabled else { try? FileManager.default.removeItem(at: copy); running = nil; lastLook = .distantPast; return }
            guard playing else { lastLook = .distantPast; return }
            guard running?.isRunning != true, abs(lastLook.timeIntervalSinceNow) >= lookAgainAfter else { return }
            lastLook = Date()
            guard let game = game(), refreshCopy() else { return }
            let p = Process()
            p.executableURL = copy; p.arguments = [String(game)]
            p.standardInput = FileHandle.nullDevice; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
            if (try? p.run()) != nil { running = p }
        }
    }
    /// Waits until everything asked so far is done (for the test)
    func settle() { queue.sync {} }

    /// Writes the copy when it isn't there or comes from another launcher version. Only its bytes: a copied download mark
    /// (com.apple.quarantine) would make macOS stop it.
    private func refreshCopy() -> Bool {
        guard let program, let wanted = try? Data(contentsOf: program) else { return false }
        let files = FileManager.default
        if (try? Data(contentsOf: copy)) == wanted, files.isExecutableFile(atPath: copy.path) { return true }
        do {
            try files.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try wanted.write(to: copy, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: copy.path)
            return true
        } catch { return false }
    }
}
