import Foundation

/// Offline support for the on-demand sections («ماذا أقول؟», «الشيطان»): owner 2026-12-18 «ابغاه يشتغل حتى بدون انترنت».
/// - The app ships a complete snapshot of each section (assets/packs/<section>/*.pack, written by the platform's
///   `app:packs -- <section> --app`), so every page opens without a network from the first launch.
/// - A newer version on the platform is downloaded WHOLE in the background (every file, size + sha256) into its own
///   folder and becomes the one in use at the next opening of the app; the version in use is never left half there.
/// - A version whose files were fetched one by one by an older build is completed in the background the same way.
enum SectionFiles {
    /// The bundled snapshot file (`index.json` → packs/<section>/index.pack), when the app has one.
    static func bundled(_ section: String, _ file: String) -> URL? {
        let base = (file as NSString).deletingPathExtension
        guard let u = PackStore.bundleRoot?.appendingPathComponent("\(section)/\(base).pack"),
              FileManager.default.fileExists(atPath: u.path) else { return nil }
        return u
    }

    private static var bundledVersions: [String: String] = [:]
    private static let lock = NSLock()

    /// The version of the bundled snapshot (`"version"` is the third key of every index).
    static func bundledVersion(_ section: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        if let v = bundledVersions[section] { return v }
        guard let u = bundled(section, "index.json"), let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        guard let head = try? h.read(upToCount: 2048) else { return nil }
        let s = String(decoding: head, as: UTF8.self)
        guard let r = s.range(of: "\"version\":\"") else { return nil }
        let rest = s[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        let v = String(rest[..<end])
        bundledVersions[section] = v
        return v
    }

    /// A file of `version` on this device: the downloaded copy, else the bundled one when it is the same version.
    static func local(_ section: String, _ version: String, _ file: String, in dir: URL, bytes: Int64? = nil) -> URL? {
        let u = dir.appendingPathComponent(file)
        let fm = FileManager.default
        if fm.fileExists(atPath: u.path) {
            if let bytes {
                let size = ((try? fm.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1
                if size == bytes { return u }
            } else {
                return u
            }
        }
        if bundledVersion(section) == version { return bundled(section, file) }
        return nil
    }

    /// Once per launch: a new app build (new bundled snapshot) drops the downloads of an older one, and versions other
    /// than the one saved as in use are removed (a background download that finished last time is now in use).
    static func prepare(_ section: String, savedKey: String, root: URL) {
        let d = UserDefaults.standard
        let bundleKey = "\(section).bundle"
        if let b = bundledVersion(section), d.string(forKey: bundleKey) != b {
            d.removeObject(forKey: savedKey)
            d.set(b, forKey: bundleKey)
        }
        let keep = d.string(forKey: savedKey)
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return }
        for u in items where u.lastPathComponent != keep { try? fm.removeItem(at: u) }
    }

    /// Downloads every missing file of `m` in the background. Same version as the one in use: straight into its folder.
    /// Another version: into a temporary folder, checked (`checkIndex`), then moved into place and saved as the version
    /// to use from the next opening. Failures leave things as they were (tried again at the next opening).
    static func complete(_ section: String, _ m: SectionManifest, savedKey: String, root: URL,
                         fetch: @escaping @Sendable (_ file: PackFileRef, _ into: URL) async throws -> Void,
                         checkIndex: @escaping @Sendable (_ index: URL) -> Bool) {
        guard PackDownloader.isSafeName(m.version), m.version.hasPrefix(section + "-"),
              m.files.contains(where: { $0.file == "index.json" }),
              m.files.allSatisfy({ PackDownloader.isSafeName($0.file) && $0.file.hasSuffix(".json") }) else { return }
        lock.lock()
        if running.contains(section) { lock.unlock(); return }
        running.insert(section)
        lock.unlock()
        Task.detached(priority: .utility) {
            defer { lock.lock(); running.remove(section); lock.unlock() }
            let fm = FileManager.default
            let current = UserDefaults.standard.string(forKey: savedKey)
            let target = root.appendingPathComponent(m.version, isDirectory: true)
            let inPlace = current == m.version
            let work = inPlace ? target : root.appendingPathComponent(".tmp-\(m.version)", isDirectory: true)
            try? fm.createDirectory(at: work, withIntermediateDirectories: true)
            PackStore.excludeFromBackup()
            do {
                for f in m.files {
                    let u = work.appendingPathComponent(f.file)
                    let size = ((try? fm.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1
                    if size == f.bytes { continue }
                    try await fetch(f, work)
                }
                if inPlace { return }
                guard checkIndex(work.appendingPathComponent("index.json")) else { throw PackSyncError.invalid }
                if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
                try fm.moveItem(at: work, to: target)
                UserDefaults.standard.set(m.version, forKey: savedKey)
            } catch {
                if !inPlace { try? fm.removeItem(at: work) }
            }
        }
    }

    private static var running = Set<String>()
}
