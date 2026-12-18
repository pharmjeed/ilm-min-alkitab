import Foundation

/// «الشيطان (العدو الأوحد)» content, downloaded on demand like «ماذا أقول؟» (`QawlStore`): the index (~55 KB) when the
/// section is first opened in a launch (the manifest is asked once per launch; a newer version replaces the saved one,
/// a failure falls back to the saved index), each part file (≤ ~0.7 MB) the first time one of its axes is opened, and
/// search.json / a reference table when a page needs it. Files live in Application Support/packs/shaytan/<version>/
/// and every file is checked against its size and sha256 before it is kept.
enum ShaytanError: Error {
    case network, notPublished, tooNew, invalid, unknown

    var message: String {
        switch self {
        case .network: return "تعذّر تنزيل محتوى القسم. تحقّق من اتصالك بالإنترنت ثم حاول مرة أخرى."
        case .notPublished: return "لم يُنشر هذا القسم بعد."
        case .tooNew: return "في المنصة نسخة أحدث من هذا القسم تحتاج إصدارًا أحدث من التطبيق."
        case .invalid: return "وصل ملفٌ غير مطابق، فلم يُعتمد. حاول مرة أخرى."
        case .unknown: return "لم نجد هذه الصفحة في النسخة الحالية من القسم."
        }
    }
    var canRetry: Bool {
        switch self {
        case .network, .invalid: return true
        default: return false
        }
    }
}

/// The decoded index with its lookups (lib/shaytan/view.ts familyById, axisById, itemLinks, quranRefFp, hadithFp).
final class ShaytanIndexData: @unchecked Sendable {
    let index: ShaytanIndex
    private let familiesById: [Int: ShaytanFamily]
    private let axesById: [Int: ShaytanAxis]
    private let refsByFile: [String: ShaytanChunkRef]
    /// fp → its axis
    let axisOf: [String: Int]
    private let surahNo: [String: Int]

    init(_ ix: ShaytanIndex) {
        index = ix
        familiesById = Dictionary(ix.families.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        axesById = Dictionary(ix.axes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        refsByFile = Dictionary(ix.chunks.map { ($0.file, $0) }, uniquingKeysWith: { a, _ in a })
        var m: [String: Int] = [:]
        for a in ix.axes { for fp in a.itemIds { m[fp] = a.id } }
        axisOf = m
        surahNo = Dictionary(ix.surahs.map { ($0.name, $0.number) }, uniquingKeysWith: { a, _ in a })
    }

    var families: [ShaytanFamily] { index.families }
    func family(_ id: Int) -> ShaytanFamily? { familiesById[id] }
    func axis(_ id: Int) -> ShaytanAxis? { axesById[id] }
    func axes(of f: ShaytanFamily) -> [ShaytanAxis] { f.axisIds.compactMap { axesById[$0] } }
    func chunkRef(_ file: String) -> ShaytanChunkRef? { refsByFile[file] }
    func ref(titled title: String) -> ShaytanRefInfo? { index.refs.first { $0.title == title } }

    /// Verses and hadiths of a family (appendix included).
    func totals(_ f: ShaytanFamily) -> (quran: Int, sunnah: Int) {
        axes(of: f).reduce((0, 0)) { ($0.0 + $1.quranTotal, $0.1 + $1.sunnahTotal) }
    }

    /// «البقرة 102» → its item fp (main verse first, else appendix), or nil.
    func quranRefFp(_ ref: String) -> String? {
        let s = ref.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let sp = s.lastIndex(of: " ") else { return nil }
        let name = s[..<sp].trimmingCharacters(in: .whitespaces)
        let num = s[s.index(after: sp)...]
        guard !num.isEmpty, num.allSatisfy({ $0.isASCII && $0.isNumber }), let no = surahNo[name] else { return nil }
        for pre in ["q", "qa"] where axisOf["\(pre)-\(no)-\(num)"] != nil { return "\(pre)-\(no)-\(num)" }
        return nil
    }

    /// dorar id → hadith fp, or nil.
    func hadithFp(_ id: String) -> String? {
        for pre in ["h", "ha"] where axisOf["\(pre)-\(id)"] != nil { return "\(pre)-\(id)" }
        return nil
    }
}

/// An axis with its items in the axis order (hidden ones still in: the views filter them).
struct ShaytanAxisData {
    let axis: ShaytanAxis
    let items: [ShaytanItem]
}

actor ShaytanStore {
    static let shared = ShaytanStore()

    private var indexTask: Task<ShaytanIndexData, Error>?
    private var partTasks: [String: Task<[ShaytanItem], Error>] = [:]
    private var fileTasks: [String: Task<URL, Error>] = [:]

    // MARK: files

    private static let section = "shaytan"
    private static let savedKey = "shaytan.version"

    private static var root: URL { PackStore.downloadsRoot.appendingPathComponent(section, isDirectory: true) }
    private static func dir(_ version: String) -> URL { root.appendingPathComponent(version, isDirectory: true) }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 180
        return URLSession(configuration: c)
    }()

    private struct Manifest: Decodable {
        struct Sections: Decodable { let shaytan: SectionManifest? }
        let sections: Sections
    }

    private static func decode<T: Decodable>(_ type: T.Type, _ url: URL) throws -> T {
        try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    // MARK: index

    func index() async throws -> ShaytanIndexData {
        let task: Task<ShaytanIndexData, Error>
        if let running = indexTask {
            task = running
        } else {
            task = Task.detached(priority: .userInitiated) { try await Self.loadIndex() }
            indexTask = task
        }
        do {
            return try await task.value
        } catch {
            indexTask = nil
            throw error
        }
    }

    private static func savedIndex() -> ShaytanIndex? {
        guard let v = UserDefaults.standard.string(forKey: savedKey), PackDownloader.isSafeName(v) else { return nil }
        guard let ix = try? decode(ShaytanIndex.self, dir(v).appendingPathComponent("index.json")), ix.version == v else { return nil }
        return ix
    }

    private static var prepared = false

    /// The bundled snapshot's index, when the app has one.
    private static func bundledIndex() -> ShaytanIndex? {
        guard let u = SectionFiles.bundled(section, "index.json"), let ix = try? decode(ShaytanIndex.self, u) else { return nil }
        return ix
    }

    /// The version in use opens at once from this device (the saved download, else the bundled snapshot); the manifest
    /// is asked once per launch and a newer version is downloaded whole in the background for the next opening.
    private static func loadIndex() async throws -> ShaytanIndexData {
        if !prepared {
            prepared = true
            SectionFiles.prepare(section, savedKey: savedKey, root: root)
        }
        let current = savedIndex() ?? bundledIndex()
        do {
            let m = try await fetchManifest()
            if m.schema > PackDownloader.supportedSchema {
                if let current { return ShaytanIndexData(current) }
                throw ShaytanError.tooNew
            }
            if let current {
                // a newer version, or the saved one with files still missing (fetched page by page by an older build)
                if current.version != m.version || UserDefaults.standard.string(forKey: savedKey) == current.version { complete(m) }
                return ShaytanIndexData(current)
            }
            let fresh = try await downloadIndex(m)
            UserDefaults.standard.set(fresh.version, forKey: savedKey)
            complete(m)
            return ShaytanIndexData(fresh)
        } catch {
            if let current { return ShaytanIndexData(current) } // offline: the version on this device as it is
            throw (error as? ShaytanError) ?? .network
        }
    }

    private static func complete(_ m: SectionManifest) {
        SectionFiles.complete(section, m, savedKey: savedKey, root: root,
                              fetch: { f, into in
                                  _ = try await fetch(version: m.version, file: f.file, bytes: f.bytes, sha256: f.sha256, into: into)
                              },
                              checkIndex: { u in (try? decode(ShaytanIndex.self, u))?.version == m.version })
    }

    private static func fetchManifest() async throws -> SectionManifest {
        let pair: (Data, URLResponse)
        do { pair = try await session.data(from: Site.url("/api/app/v1/manifest")) } catch { throw ShaytanError.network }
        guard let http = pair.1 as? HTTPURLResponse else { throw ShaytanError.network }
        if http.statusCode == 404 { throw ShaytanError.notPublished }
        guard http.statusCode == 200 else { throw ShaytanError.network }
        let m: Manifest
        do { m = try JSONDecoder().decode(Manifest.self, from: pair.0) } catch { throw ShaytanError.invalid }
        guard let s = m.sections.shaytan else { throw ShaytanError.notPublished }
        return s
    }

    private static func downloadIndex(_ m: SectionManifest) async throws -> ShaytanIndex {
        let names = m.files.map(\.file)
        guard PackDownloader.isSafeName(m.version), m.version.hasPrefix(section + "-"),
              names.allSatisfy({ PackDownloader.isSafeName($0) && $0.hasSuffix(".json") }),
              let ref = m.files.first(where: { $0.file == "index.json" }) else { throw ShaytanError.invalid }
        let dest = dir(m.version)
        try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
        PackStore.excludeFromBackup()
        let url = try await fetch(version: m.version, file: ref.file, bytes: ref.bytes, sha256: ref.sha256, into: dest)
        let ix: ShaytanIndex
        do { ix = try decode(ShaytanIndex.self, url) } catch {
            try? FileManager.default.removeItem(at: url)
            throw ShaytanError.invalid
        }
        let listed = Set(names)
        guard ix.version == m.version, !ix.families.isEmpty,
              ix.chunks.allSatisfy({ listed.contains($0.file) && PackDownloader.isSafeName($0.file) }),
              ix.extras.values.allSatisfy({ listed.contains($0.file) && PackDownloader.isSafeName($0.file) }) else {
            try? FileManager.default.removeItem(at: url)
            throw ShaytanError.invalid
        }
        return ix
    }

    /// GET /api/app/v1/packs/shaytan/<version>/<file>, size + sha256 checked, then moved into `dir`.
    private static func fetch(version: String, file: String, bytes: Int64, sha256: String, into dir: URL) async throws -> URL {
        let url = Site.url("/api/app/v1/packs/\(section)/\(version)/\(file)")
        let pair: (URL, URLResponse)
        do { pair = try await session.download(from: url) } catch { throw ShaytanError.network }
        let (loc, resp) = pair
        let fm = FileManager.default
        defer { try? fm.removeItem(at: loc) }
        guard let http = resp as? HTTPURLResponse else { throw ShaytanError.network }
        if http.statusCode == 404 { throw ShaytanError.notPublished }
        guard http.statusCode == 200 else { throw ShaytanError.network }
        let size = ((try? fm.attributesOfItem(atPath: loc.path))?[.size] as? NSNumber)?.int64Value ?? -1
        guard size == bytes, (try? PackDownloader.sha256Hex(loc)) == sha256.lowercased() else { throw ShaytanError.invalid }
        let dest = dir.appendingPathComponent(file)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest.path) { try? fm.removeItem(at: dest) }
        do { try fm.moveItem(at: loc, to: dest) } catch { throw ShaytanError.invalid }
        return dest
    }

    private func forget(_ error: Error) -> Error {
        // the version in use is no longer served: ask the manifest again on the next try
        if (error as? ShaytanError) == .notPublished {
            indexTask = nil
            partTasks.removeAll()
            fileTasks.removeAll()
            return ShaytanError.network
        }
        return error
    }

    // MARK: parts

    private func part(_ file: String, _ ix: ShaytanIndexData) async throws -> [ShaytanItem] {
        let task: Task<[ShaytanItem], Error>
        if let running = partTasks[file] {
            task = running
        } else {
            guard let ref = ix.chunkRef(file) else { throw ShaytanError.invalid }
            let version = ix.index.version
            task = Task.detached(priority: .userInitiated) {
                if let local = SectionFiles.local(Self.section, version, file, in: Self.dir(version)),
                   let chunk = try? Self.decode(ShaytanChunk.self, local), chunk.version == version { return chunk.items }
                let url = try await Self.fetch(version: version, file: file, bytes: ref.bytes, sha256: ref.sha256,
                                               into: Self.dir(version))
                guard let chunk = try? Self.decode(ShaytanChunk.self, url), chunk.version == version else {
                    try? FileManager.default.removeItem(at: url)
                    throw ShaytanError.invalid
                }
                return chunk.items
            }
            partTasks[file] = task
        }
        do {
            return try await task.value
        } catch {
            partTasks[file] = nil
            throw forget(error)
        }
    }

    /// An axis's items in the axis order, from its part file(s).
    func axisData(_ axisId: Int) async throws -> ShaytanAxisData {
        let ix = try await index()
        guard let axis = ix.axis(axisId) else { throw ShaytanError.unknown }
        var byFp: [String: ShaytanItem] = [:]
        try await withThrowingTaskGroup(of: [ShaytanItem].self) { group in
            for f in axis.chunks { group.addTask { try await self.part(f, ix) } }
            for try await items in group {
                for it in items where it.axisId == axisId { byFp[it.fp] = it }
            }
        }
        return ShaytanAxisData(axis: axis, items: axis.itemIds.compactMap { byFp[$0] })
    }

    /// Items by fp, read from their axes' parts (unknown ones left out).
    func items(_ fps: [String]) async throws -> [String: ShaytanItem] {
        let ix = try await index()
        var axisIds: [Int] = []
        for fp in fps { if let a = ix.axisOf[fp], !axisIds.contains(a) { axisIds.append(a) } }
        let want = Set(fps)
        var out: [String: ShaytanItem] = [:]
        try await withThrowingTaskGroup(of: ShaytanAxisData.self) { group in
            for a in axisIds { group.addTask { try await self.axisData(a) } }
            for try await d in group { for it in d.items where want.contains(it.fp) { out[it.fp] = it } }
        }
        return out
    }

    func item(_ fp: String) async throws -> ShaytanItem {
        guard let it = try await items([fp])[fp] else { throw ShaytanError.unknown }
        return it
    }

    // MARK: extras (search.json, ref-NN.json)

    private func extra(_ key: String, _ ix: ShaytanIndexData) async throws -> URL {
        guard let ref = ix.index.extras[key] else { throw ShaytanError.unknown }
        let task: Task<URL, Error>
        if let running = fileTasks[key] {
            task = running
        } else {
            let version = ix.index.version
            task = Task.detached(priority: .userInitiated) {
                if let local = SectionFiles.local(Self.section, version, ref.file, in: Self.dir(version), bytes: ref.bytes) {
                    return local
                }
                return try await Self.fetch(version: version, file: ref.file, bytes: ref.bytes, sha256: ref.sha256,
                                            into: Self.dir(version))
            }
            fileTasks[key] = task
        }
        do {
            return try await task.value
        } catch {
            fileTasks[key] = nil
            throw forget(error)
        }
    }

    private var searchCache: (String, [ShaytanSearchRow])?

    /// The search rows (search.json).
    func searchRows() async throws -> [ShaytanSearchRow] {
        let ix = try await index()
        if let c = searchCache, c.0 == ix.index.version { return c.1 }
        let url = try await extra("search", ix)
        let rows = try await Task.detached(priority: .userInitiated) { () throws -> [ShaytanSearchRow] in
            guard let f = try? Self.decode(ShaytanSearchFile.self, url) else {
                try? FileManager.default.removeItem(at: url)
                throw ShaytanError.invalid
            }
            return f.rows
        }.value
        searchCache = (ix.index.version, rows)
        return rows
    }

    /// A reference table by its id.
    func table(_ id: Int) async throws -> ShaytanTable {
        let ix = try await index()
        guard let r = ix.index.refs.first(where: { $0.id == id }) else { throw ShaytanError.unknown }
        let url = try await extra(String(r.file.dropLast(5)), ix)   // "ref-01.json" → "ref-01"
        return try await Task.detached(priority: .userInitiated) { () throws -> ShaytanTable in
            guard let t = try? Self.decode(ShaytanTable.self, url) else {
                try? FileManager.default.removeItem(at: url)
                throw ShaytanError.invalid
            }
            return t
        }.value
    }

    /// A reference table by its sheet title (nil when the pack has none).
    func table(titled title: String) async throws -> ShaytanTable? {
        let ix = try await index()
        guard let r = ix.ref(titled: title) else { return nil }
        return try await table(r.id)
    }
}
