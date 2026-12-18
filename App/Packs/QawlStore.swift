import Foundation

/// «ماذا أقول؟» content, downloaded on demand (the section is ~19 MB, so it is not bundled and not part of `PackSync`):
/// - the index (~90 KB) when the section is first opened in a launch: the manifest is asked once per launch; a newer
///   version replaces the saved one (and its downloaded parts), a failure falls back to the saved index if there is one;
/// - each part file (≤ ~0.8 MB) the first time a state that lives in it is opened.
/// Files are kept in Application Support/packs/qawl/<version>/ (next to the other sections' downloads, excluded from
/// backup) and every file is checked against its size and sha256 before it is kept.
enum QawlError: Error {
    case network, notPublished, tooNew, invalid, unknownState, unknownItem

    /// Calm Arabic wording for the loading screens.
    var message: String {
        switch self {
        case .network: return "تعذّر تنزيل الأقوال. تحقّق من اتصالك بالإنترنت ثم حاول مرة أخرى."
        case .notPublished: return "لم تُنشر الأقوال بعد."
        case .tooNew: return "في المنصة نسخة أحدث من الأقوال تحتاج إصدارًا أحدث من التطبيق."
        case .invalid: return "وصل ملفٌ غير مطابق، فلم يُعتمد. حاول مرة أخرى."
        case .unknownState, .unknownItem: return "لم نجد هذه الصفحة في النسخة الحالية من الأقوال."
        }
    }
    var canRetry: Bool {
        switch self {
        case .network, .invalid: return true
        default: return false
        }
    }
}

/// The decoded index with its lookups.
final class QawlIndexData: @unchecked Sendable {
    let index: QawlIndex
    private let catsById: [Int: QawlCat]
    private let statesById: [Int: QawlState]
    private let refsByFile: [String: QawlChunkRef]

    init(_ ix: QawlIndex) {
        index = ix
        catsById = Dictionary(ix.cats.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        statesById = Dictionary(ix.states.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        refsByFile = Dictionary(ix.chunks.map { ($0.file, $0) }, uniquingKeysWith: { a, _ in a })
    }

    var cats: [QawlCat] { index.cats }
    func cat(_ id: Int) -> QawlCat? { catsById[id] }
    func state(_ id: Int) -> QawlState? { statesById[id] }
    func states(of c: QawlCat) -> [QawlState] { c.stateIds.compactMap { statesById[$0] } }
    func chunkRef(_ file: String) -> QawlChunkRef? { refsByFile[file] }
}

/// A state's sayings: the visible cards in sheet order and every row of the state (members included).
struct QawlStateData {
    let state: QawlState
    let cards: [QawlItem]
    let byId: [String: QawlItem]
    let byFp: [String: QawlItem]
}

/// The website's saying page data (lib/qawl/site.ts getQawlItem).
struct QawlSayingData {
    let item: QawlItem
    let state: QawlState
    /// For a member: its representative.
    let rep: QawlItem?
    /// For a representative: its members in sheet order.
    let members: [QawlItem]
}

actor QawlStore {
    static let shared = QawlStore()

    private var indexTask: Task<QawlIndexData, Error>?
    private var partTasks: [String: Task<[QawlItem], Error>] = [:]

    // MARK: files

    private static let section = "qawl"
    private static let savedKey = "qawl.version"

    private static var root: URL { PackStore.downloadsRoot.appendingPathComponent(section, isDirectory: true) }
    private static func dir(_ version: String) -> URL { root.appendingPathComponent(version, isDirectory: true) }

    /// Short request timeout: with a saved index the section opens from disk when the network is slow.
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 180
        return URLSession(configuration: c)
    }()

    private struct Manifest: Decodable {
        struct Sections: Decodable { let qawl: SectionManifest? }
        let sections: Sections
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ url: URL) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    // MARK: index

    func index() async throws -> QawlIndexData {
        let task: Task<QawlIndexData, Error>
        if let running = indexTask {
            task = running
        } else {
            task = Task.detached(priority: .userInitiated) { try await Self.loadIndex() }
            indexTask = task
        }
        do {
            return try await task.value
        } catch {
            indexTask = nil // «حاول مرة أخرى» asks again
            throw error
        }
    }

    /// The saved index (when it decodes and matches its folder), else nil.
    private static func savedIndex() -> QawlIndex? {
        guard let v = UserDefaults.standard.string(forKey: savedKey), PackDownloader.isSafeName(v) else { return nil }
        guard let ix = try? decode(QawlIndex.self, dir(v).appendingPathComponent("index.json")), ix.version == v else { return nil }
        return ix
    }

    private static var prepared = false

    /// The bundled snapshot's index, when the app has one.
    private static func bundledIndex() -> QawlIndex? {
        guard let u = SectionFiles.bundled(section, "index.json"), let ix = try? decode(QawlIndex.self, u) else { return nil }
        return ix
    }

    /// The version in use opens at once from this device (the saved download, else the bundled snapshot); the manifest
    /// is asked once per launch and a newer version is downloaded whole in the background for the next opening.
    private static func loadIndex() async throws -> QawlIndexData {
        if !prepared {
            prepared = true
            SectionFiles.prepare(section, savedKey: savedKey, root: root)
        }
        let current = savedIndex() ?? bundledIndex()
        do {
            let m = try await fetchManifest()
            if m.schema > PackDownloader.supportedSchema {
                if let current { return QawlIndexData(current) }
                throw QawlError.tooNew
            }
            if let current {
                // a newer version, or the saved one with files still missing (fetched page by page by an older build)
                if current.version != m.version || UserDefaults.standard.string(forKey: savedKey) == current.version { complete(m) }
                return QawlIndexData(current)
            }
            let fresh = try await downloadIndex(m)
            UserDefaults.standard.set(fresh.version, forKey: savedKey)
            complete(m)
            return QawlIndexData(fresh)
        } catch {
            if let current { return QawlIndexData(current) } // offline: the version on this device as it is
            throw (error as? QawlError) ?? .network
        }
    }

    private static func complete(_ m: SectionManifest) {
        SectionFiles.complete(section, m, savedKey: savedKey, root: root,
                              fetch: { f, into in
                                  _ = try await fetch(version: m.version, file: f.file, bytes: f.bytes, sha256: f.sha256, into: into)
                              },
                              checkIndex: { u in (try? decode(QawlIndex.self, u))?.version == m.version })
    }

    private static func fetchManifest() async throws -> SectionManifest {
        let pair: (Data, URLResponse)
        do { pair = try await session.data(from: Site.url("/api/app/v1/manifest")) } catch { throw QawlError.network }
        guard let http = pair.1 as? HTTPURLResponse else { throw QawlError.network }
        if http.statusCode == 404 { throw QawlError.notPublished }
        guard http.statusCode == 200 else { throw QawlError.network }
        let m: Manifest
        do { m = try JSONDecoder().decode(Manifest.self, from: pair.0) } catch { throw QawlError.invalid }
        guard let q = m.sections.qawl else { throw QawlError.notPublished }
        return q
    }

    private static func downloadIndex(_ m: SectionManifest) async throws -> QawlIndex {
        let names = m.files.map(\.file)
        guard PackDownloader.isSafeName(m.version), m.version.hasPrefix(section + "-"),
              names.allSatisfy({ PackDownloader.isSafeName($0) && $0.hasSuffix(".json") }),
              let ref = m.files.first(where: { $0.file == "index.json" }) else { throw QawlError.invalid }
        let dest = dir(m.version)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        PackStore.excludeFromBackup()
        let url = try await fetch(version: m.version, file: ref.file, bytes: ref.bytes, sha256: ref.sha256, into: dest)
        let ix: QawlIndex
        do { ix = try decode(QawlIndex.self, url) } catch {
            try? FileManager.default.removeItem(at: url)
            throw QawlError.invalid
        }
        let listed = Set(names)
        guard ix.version == m.version, !ix.cats.isEmpty,
              ix.chunks.allSatisfy({ listed.contains($0.file) && PackDownloader.isSafeName($0.file) }) else {
            try? FileManager.default.removeItem(at: url)
            throw QawlError.invalid
        }
        return ix
    }

    /// GET /api/app/v1/packs/qawl/<version>/<file> (exact URL), size + sha256 checked, then moved into `dir`.
    private static func fetch(version: String, file: String, bytes: Int64, sha256: String, into dir: URL) async throws -> URL {
        let url = Site.url("/api/app/v1/packs/\(section)/\(version)/\(file)")
        let pair: (URL, URLResponse)
        do { pair = try await session.download(from: url) } catch { throw QawlError.network }
        let (loc, resp) = pair
        let fm = FileManager.default
        defer { try? fm.removeItem(at: loc) }
        guard let http = resp as? HTTPURLResponse else { throw QawlError.network }
        if http.statusCode == 404 { throw QawlError.notPublished }
        guard http.statusCode == 200 else { throw QawlError.network }
        let size = ((try? fm.attributesOfItem(atPath: loc.path))?[.size] as? NSNumber)?.int64Value ?? -1
        guard size == bytes, (try? PackDownloader.sha256Hex(loc)) == sha256.lowercased() else { throw QawlError.invalid }
        let dest = dir.appendingPathComponent(file)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: dest) }
        do { try fm.moveItem(at: loc, to: dest) } catch { throw QawlError.invalid }
        return dest
    }

    // MARK: parts

    private func part(_ file: String, _ ix: QawlIndexData) async throws -> [QawlItem] {
        let task: Task<[QawlItem], Error>
        if let running = partTasks[file] {
            task = running
        } else {
            guard let ref = ix.chunkRef(file) else { throw QawlError.invalid }
            let version = ix.index.version
            task = Task.detached(priority: .userInitiated) {
                if let local = SectionFiles.local(Self.section, version, file, in: Self.dir(version)),
                   let chunk = try? Self.decode(QawlChunk.self, local), chunk.version == version { return chunk.items }
                let url = try await Self.fetch(version: version, file: file, bytes: ref.bytes, sha256: ref.sha256,
                                               into: Self.dir(version))
                guard let chunk = try? Self.decode(QawlChunk.self, url), chunk.version == version else {
                    try? FileManager.default.removeItem(at: url)
                    throw QawlError.invalid
                }
                return chunk.items
            }
            partTasks[file] = task
        }
        do {
            return try await task.value
        } catch {
            partTasks[file] = nil
            // the version in use is no longer served: ask the manifest again on the next try
            if (error as? QawlError) == .notPublished { indexTask = nil; partTasks.removeAll(); throw QawlError.network }
            throw error
        }
    }

    /// Every row of a state, from its part file(s), downloaded in parallel when missing.
    func stateData(_ stateId: Int) async throws -> QawlStateData {
        let ix = try await index()
        guard let state = ix.state(stateId) else { throw QawlError.unknownState }
        var rows: [QawlItem] = []
        try await withThrowingTaskGroup(of: (Int, [QawlItem]).self) { group in
            for (i, f) in state.chunks.enumerated() {
                group.addTask {
                    let items = try await self.part(f, ix)
                    return (i, items)
                }
            }
            var got: [(Int, [QawlItem])] = []
            for try await r in group { got.append(r) }
            for (_, items) in got.sorted(by: { $0.0 < $1.0 }) { rows += items.filter { $0.stateId == stateId } }
        }
        let byId = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let byFp = Dictionary(rows.map { ($0.fp, $0) }, uniquingKeysWith: { a, _ in a })
        return QawlStateData(state: state, cards: state.itemIds.compactMap { byId[$0] }, byId: byId, byFp: byFp)
    }

    func saying(fp: String, stateId: Int) async throws -> QawlSayingData {
        var found: QawlStateData? = nil
        do {
            found = try await stateData(stateId)
        } catch let e as QawlError where e == .unknownState {
            // the state number is gone in this version: looked for below
        }
        if found?.byFp[fp] == nil {
            // a saved saying whose state number moved in a newer version: look for it in the other states
            found = nil
            let ix = try await index()
            for st in ix.index.states where st.id != stateId {
                let x = try await stateData(st.id)
                if x.byFp[fp] != nil { found = x; break }
            }
        }
        guard let d = found, let item = d.byFp[fp] else { throw QawlError.unknownItem }
        let rep = item.repOf.flatMap { d.byId[$0] }
        let members = (item.similar ?? []).compactMap { d.byId[$0] }
        return QawlSayingData(item: item, state: d.state, rep: rep, members: members)
    }
}
