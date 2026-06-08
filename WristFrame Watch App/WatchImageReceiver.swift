import Foundation
import Combine
import WatchConnectivity

final class WatchImageReceiver: NSObject, ObservableObject {
    private weak var store: ImageStore?
    private let chunkDirectoryName = "IncomingImageChunks"
    private var session: WCSession? {
        WCSession.isSupported() ? WCSession.default : nil
    }

    @MainActor
    func configure(store: ImageStore) {
        self.store = store
        guard let session else { return }
        session.delegate = self

        if session.activationState == .activated {
            applyApplicationContext(session.receivedApplicationContext)
        } else {
            session.activate()
        }
    }

    @MainActor
    private func applyApplicationContext(_ applicationContext: [String: Any]) {
        guard let store else {
            return
        }

        if let data = applicationContext["library"] as? Data,
           let library = try? JSONDecoder().decode(WatchImageLibrary.self, from: data) {
            try? store.replaceLibrary(library)
        }

        receiveImageData(from: applicationContext)
        receiveImageChunk(from: applicationContext)
    }

    @MainActor
    private func receiveFile(_ file: WCSessionFile) {
        guard let filename = file.metadata?["filename"] as? String,
              let store else {
            return
        }

        try? store.copyImageFile(from: file.fileURL, filename: filename)
        store.reload()
    }

    @MainActor
    private func receiveImageData(from payload: [String: Any]) {
        guard let filename = payload["filename"] as? String,
              let data = payload["imageData"] as? Data,
              let store else {
            return
        }

        let temporaryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("png")

        do {
            try data.write(to: temporaryURL, options: .atomic)
            try store.copyImageFile(from: temporaryURL, filename: filename)
            try? FileManager.default.removeItem(at: temporaryURL)
            store.reload()
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
        }
    }

    @MainActor
    private func receiveImageChunk(from payload: [String: Any]) {
        guard let id = payload["id"] as? String,
              let filename = payload["filename"] as? String,
              let chunkIndex = payload["chunkIndex"] as? Int,
              let chunkCount = payload["chunkCount"] as? Int,
              let chunk = payload["imageChunk"] as? Data,
              chunkIndex >= 0,
              chunkCount > 0,
              chunkIndex < chunkCount,
              let store else {
            return
        }

        let fileManager = FileManager.default
        let transferDirectory = fileManager.temporaryDirectory
            .appendingPathComponent(chunkDirectoryName, isDirectory: true)
            .appendingPathComponent(id, isDirectory: true)

        do {
            try fileManager.createDirectory(at: transferDirectory, withIntermediateDirectories: true)
            let chunkURL = transferDirectory.appendingPathComponent("\(chunkIndex).part")
            try chunk.write(to: chunkURL, options: .atomic)

            let receivedChunks = try fileManager.contentsOfDirectory(
                at: transferDirectory,
                includingPropertiesForKeys: nil
            )
            .filter { $0.pathExtension == "part" }

            guard receivedChunks.count == chunkCount else { return }

            var imageData = Data()
            for index in 0..<chunkCount {
                let partURL = transferDirectory.appendingPathComponent("\(index).part")
                imageData.append(try Data(contentsOf: partURL))
            }

            let assembledURL = fileManager.temporaryDirectory
                .appendingPathComponent(UUID().uuidString)
                .appendingPathExtension("png")
            try imageData.write(to: assembledURL, options: .atomic)
            try store.copyImageFile(from: assembledURL, filename: filename)
            try? fileManager.removeItem(at: assembledURL)
            try? fileManager.removeItem(at: transferDirectory)
            store.reload()
        } catch {
            try? fileManager.removeItem(at: transferDirectory)
        }
    }
}

extension WatchImageReceiver: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        Task { @MainActor in
            self.applyApplicationContext(session.receivedApplicationContext)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in
            self.applyApplicationContext(applicationContext)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in
            self.applyApplicationContext(message)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        Task { @MainActor in
            self.applyApplicationContext(userInfo)
        }
    }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        Task { @MainActor in
            self.receiveFile(file)
        }
    }
}
