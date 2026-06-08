import Foundation
import Combine
import WatchConnectivity

final class WatchSyncManager: NSObject, ObservableObject {
    static let shared = WatchSyncManager()

    private let imageChunkSize = 32 * 1024
    private weak var store: ImageStore?
    private var pendingSync = false
    private var session: WCSession? {
        WCSession.isSupported() ? WCSession.default : nil
    }

    @MainActor
    func configure(store: ImageStore) {
        self.store = store
        guard let session else { return }
        session.delegate = self

        if session.activationState == .activated {
            syncLibrary()
        } else {
            pendingSync = true
            session.activate()
        }
    }

    @MainActor
    func syncLibrary() {
        guard let store, let session else { return }

        guard session.activationState == .activated else {
            pendingSync = true
            session.activate()
            return
        }

        #if os(iOS)
        guard session.isPaired, session.isWatchAppInstalled else {
            pendingSync = true
            return
        }
        #endif

        pendingSync = false
        let payload = makePayload(from: store.library)
        try? session.updateApplicationContext(payload)

        if session.isReachable {
            session.sendMessage(payload, replyHandler: nil)
        }

        for image in store.images {
            let url = store.imageURL(for: image)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            session.transferFile(url, metadata: [
                "id": image.id.uuidString,
                "filename": image.filename
            ])

            if session.isReachable, let data = try? Data(contentsOf: url) {
                sendImageData(data, image: image, session: session)
            }
        }
    }

    @MainActor
    private func makePayload(from library: WatchImageLibrary) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(library) else {
            return [:]
        }
        return ["library": data]
    }

    private func sendImageData(_ data: Data, image: WatchImage, session: WCSession) {
        let chunkCount = max(Int(ceil(Double(data.count) / Double(imageChunkSize))), 1)

        for chunkIndex in 0..<chunkCount {
            let start = chunkIndex * imageChunkSize
            let end = min(start + imageChunkSize, data.count)
            let chunk = data.subdata(in: start..<end)

            session.sendMessage([
                "id": image.id.uuidString,
                "filename": image.filename,
                "chunkIndex": chunkIndex,
                "chunkCount": chunkCount,
                "imageChunk": chunk
            ], replyHandler: nil)
        }
    }
}

extension WatchSyncManager: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            guard activationState == .activated else { return }
            if self.pendingSync {
                self.syncLibrary()
            }
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
}
