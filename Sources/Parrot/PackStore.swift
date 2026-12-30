import CryptoKit
import Foundation
import ParrotCore

/// Which language packs are on this Mac, and downloads of the rest from Telegram's Hugging Face page.
@MainActor final class PackStore: NSObject, ObservableObject {
    enum Status: Equatable { case missing, downloading(Double), ready, failed(String) }

    let catalog: Catalog
    let languages: [Language]
    let support: URL
    @Published private(set) var status: [String: Status] = [:]
    var onReady: (() -> Void)?
    private var tasks: [String: (task: URLSessionDownloadTask, watch: NSKeyValueObservation)] = [:]

    override init() {
        let res = Bundle.main.resourceURL!
        support = res.appending(path: "Models")
        catalog = try! Catalog(contentsOf: res.appending(path: "packs.json"))
        languages = catalog.languages
        super.init()
        for p in catalog.packs where FileManager.default.fileExists(atPath: file(p).path) { status[p.id] = .ready }
    }

    func file(_ p: Pack) -> URL {
        p.id == Catalog.bundledPack ? support.appending(path: "\(p.id).tzf") : Home.url.appending(path: "Models/\(p.id).tzf")
    }
    func status(_ p: Pack) -> Status { status[p.id] ?? .missing }
    func language(_ code: String) -> Language? { languages.first { $0.code == code } }

    func download(_ p: Pack) {
        switch status(p) { case .ready, .downloading: return; default: break }
        status[p.id] = .downloading(0)
        let target = file(p)
        let task = URLSession.shared.downloadTask(with: catalog.url(for: p)) { [weak self] tmp, resp, err in
            // Runs off the main thread; the temporary file only lives until this returns.
            let result: Status
            if let tmp, (resp as? HTTPURLResponse)?.statusCode == 200 {
                do { try Self.install(tmp, sha256: p.sha256, to: target); result = .ready }
                catch { result = .failed(error.localizedDescription) }
            } else {
                result = .failed(err?.localizedDescription ?? "The server did not send the file")
            }
            Task { @MainActor in
                self?.tasks[p.id] = nil
                self?.status[p.id] = result
                if result == .ready { self?.onReady?() }
            }
        }
        let watch = task.progress.observe(\.fractionCompleted) { [weak self] pr, _ in
            let f = pr.fractionCompleted
            Task { @MainActor in
                if case .downloading(let old) = self?.status[p.id], f - old > 0.01 { self?.status[p.id] = .downloading(f) }
            }
        }
        tasks[p.id] = (task, watch)
        task.resume()
    }

    func remove(_ p: Pack) {
        guard p.id != Catalog.bundledPack else { return }
        try? FileManager.default.removeItem(at: file(p))
        status[p.id] = nil
    }

    nonisolated private static func install(_ tmp: URL, sha256: String, to target: URL) throws {
        let hash = SHA256.hash(data: try Data(contentsOf: tmp, options: .mappedIfSafe))
        guard hash.map({ String(format: "%02x", $0) }).joined() == sha256 else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSLocalizedDescriptionKey: "The download was damaged, so try again"])
        }
        let part = target.appendingPathExtension("part")
        try gunzip(tmp, to: part)
        _ = try? FileManager.default.removeItem(at: target)
        try FileManager.default.moveItem(at: part, to: target)
    }
}
