#if NATIVE_MODULE
import AppKit

@MainActor
enum PersonalWorkspaces {
    private struct Checkpoint: Codable {
        var presentation: UUID
        var row: Session.Shape
    }

    private static var loaded: [UUID: Checkpoint] = [:]
    private static weak var recent: Browser?

    static func focused(_ browser: Browser) {
        if isEligible(browser) { recent = browser }
    }

    static func captureCurrent() -> [String: Any]? {
        let candidates = Browsers.all.filter(isEligible)
        guard let browser = candidates.first(where: { $0.window?.isKeyWindow == true })
            ?? recent.flatMap({ isEligible($0) ? $0 : nil })
            ?? (candidates.count == 1 ? candidates.first : nil) else { return nil }
        return capture(browser)
    }

    private static func file(_ id: UUID) -> URL {
        Store.file("workspace-\(id.uuidString).json")
    }

    private static func checkpoint(_ id: UUID) -> Checkpoint? {
        if let saved = loaded[id] { return saved }
        guard let data = try? Data(contentsOf: file(id)),
              let saved = try? JSONDecoder().decode(Checkpoint.self, from: data) else { return nil }
        loaded[id] = saved
        return saved
    }

    static func isEligible(_ browser: Browser) -> Bool {
        browser.isOpen && !browser.isPopup && !browser.transientWindow && browser.mergeID == nil
    }

    private static func descriptor(_ space: Space, saved: Bool) -> [String: Any] {
        ["workspaceId": space.id.uuidString, "name": space.name, "saved": saved]
    }

    static func list() -> [[String: Any]] {
        Spaces.read().map { descriptor($0, saved: checkpoint($0.id) != nil) }
    }

    static func contains(_ id: UUID) -> Bool {
        guard let space = Spaces.read().first(where: { $0.id == id }),
              Shared.prefs.usesSpaces || Spaces.home(of: space.profileID) == id else { return false }
        return checkpoint(id) != nil
    }

    private static func capture(_ browser: Browser) -> [String: Any]? {
        let id = browser.spaceID
        guard isEligible(browser), let space = browser.spaces.first(where: { $0.id == id }),
              let row = browser.allRows()[id.uuidString] else { return nil }
        save(Checkpoint(presentation: browser.record.id, row: row), for: id, now: true)
        return descriptor(space, saved: true)
    }

    static func activate(_ id: UUID) {
        guard contains(id), let saved = checkpoint(id) else { return }
        if let browser = Browsers.all.first(where: {
            $0.record.id == saved.presentation &&
                (isEligible($0) || ($0.shut && !$0.transientWindow && !$0.isPopup && $0.window != nil))
        }) {
            if browser.spaceID != id { browser.switchSpace(to: id) }
            Browsers.show(browser)
            return
        }
        _ = SceneSlot.shared.browser
        // Give this new presentation a separate live identity from any closed-window history.
        var record = WindowRecord(space: id)
        record.rows[id.uuidString] = saved.row
        let browser = Browser(record: record, recallingWorkspace: true)
        guard browser.spaceID == id else { return }
        save(Checkpoint(presentation: record.id, row: saved.row), for: id, now: true)
        Browsers.open(browser, frame: nil)
    }

    static func checkpoint(_ browser: Browser, space: UUID, row: Session.Shape, now: Bool) {
        guard !browser.isPopup, !browser.transientWindow, loaded[space] != nil,
              checkpoint(space)?.presentation == browser.record.id else { return }
        save(Checkpoint(presentation: browser.record.id, row: row), for: space, now: now)
    }

    static func flush(_ browser: Browser) {
        guard !browser.isPopup, !browser.transientWindow else { return }
        let ids = browser.spaces.map(\.id).filter { checkpoint($0)?.presentation == browser.record.id }
        guard !ids.isEmpty else { return }
        let rows = browser.allRows()
        for id in ids {
            if let row = rows[id.uuidString] { checkpoint(browser, space: id, row: row, now: true) }
        }
    }

    static func remove(_ id: UUID) {
        loaded[id] = nil
        Disk.remove(file(id))
    }

    private static func save(_ checkpoint: Checkpoint, for id: UUID, now: Bool) {
        loaded[id] = checkpoint
        Disk.write(file(id), now: now) { try? JSONEncoder().encode(checkpoint) }
    }
}
#endif
