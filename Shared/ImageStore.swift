import Foundation
import Combine

@MainActor
final class ImageStore: ObservableObject {
    @Published private(set) var library: WatchImageLibrary = .empty

    var images: [WatchImage] {
        library.images.sorted { first, second in
            if first.sortOrder == second.sortOrder {
                return first.createdAt > second.createdAt
            }
            return first.sortOrder < second.sortOrder
        }
    }

    private let fileManager: FileManager
    private let baseURL: URL
    private let imagesURL: URL
    private let metadataURL: URL

    init(fileManager: FileManager = .default, baseURL: URL? = nil) {
        self.fileManager = fileManager
        let documents = baseURL ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.baseURL = documents
        self.imagesURL = documents.appendingPathComponent("WatchImages", isDirectory: true)
        self.metadataURL = documents.appendingPathComponent("WatchImages.json")
        load()
    }

    func imageURL(for image: WatchImage) -> URL {
        imagesURL.appendingPathComponent(image.filename)
    }

    func reload() {
        load()
    }

    @discardableResult
    func saveRenderedImage(data: Data) throws -> WatchImage {
        try prepareDirectories()

        let id = UUID()
        let filename = "\(id.uuidString).png"
        let image = WatchImage(
            id: id,
            filename: filename,
            createdAt: Date(),
            sortOrder: nextSortOrder()
        )

        try data.write(to: imageURL(for: image), options: .atomic)
        library.images.append(image)
        try saveLibrary()
        return image
    }

    func delete(_ image: WatchImage) throws {
        if fileManager.fileExists(atPath: imageURL(for: image).path) {
            try fileManager.removeItem(at: imageURL(for: image))
        }
        library.images.removeAll { $0.id == image.id }
        library.lastSelectedIndex = clampedIndex(library.lastSelectedIndex)
        try saveLibrary()
    }

    func replaceLibrary(_ newLibrary: WatchImageLibrary) throws {
        try prepareDirectories()
        library = WatchImageLibrary(
            images: newLibrary.images.sorted { $0.sortOrder < $1.sortOrder },
            lastSelectedIndex: clampedIndex(newLibrary.lastSelectedIndex, count: newLibrary.images.count)
        )
        try deleteImagesMissingFromLibrary()
        try saveLibrary()
    }

    func updateLastSelectedIndex(_ index: Int) throws {
        library.lastSelectedIndex = clampedIndex(index)
        try saveLibrary()
    }

    func imageFileExists(_ image: WatchImage) -> Bool {
        fileManager.fileExists(atPath: imageURL(for: image).path)
    }

    func copyImageFile(from temporaryURL: URL, filename: String) throws {
        try prepareDirectories()
        let destinationURL = imagesURL.appendingPathComponent(filename)
        if fileManager.fileExists(atPath: destinationURL.path) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: temporaryURL, to: destinationURL)
    }

    #if os(iOS)
    func consumeSharedInboxImages() throws -> [Data] {
        guard let containerURL = fileManager.containerURL(forSecurityApplicationGroupIdentifier: WatchFrameConstants.appGroupIdentifier) else {
            return []
        }

        let inboxURL = containerURL.appendingPathComponent(WatchFrameConstants.sharedInboxDirectoryName, isDirectory: true)
        guard fileManager.fileExists(atPath: inboxURL.path) else {
            return []
        }

        let fileURLs = try fileManager.contentsOfDirectory(
            at: inboxURL,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )
        .sorted { first, second in
            let firstDate = (try? first.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let secondDate = (try? second.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return firstDate < secondDate
        }

        var importedData: [Data] = []
        for url in fileURLs {
            if let data = try? Data(contentsOf: url), !data.isEmpty {
                importedData.append(data)
            }
            try? fileManager.removeItem(at: url)
        }
        return importedData
    }
    #endif

    private func load() {
        do {
            try prepareDirectories()
            guard fileManager.fileExists(atPath: metadataURL.path) else {
                library = .empty
                return
            }
            let data = try Data(contentsOf: metadataURL)
            library = try JSONDecoder().decode(WatchImageLibrary.self, from: data)
            library.lastSelectedIndex = clampedIndex(library.lastSelectedIndex)
        } catch {
            library = .empty
        }
    }

    private func saveLibrary() throws {
        try prepareDirectories()
        let data = try JSONEncoder().encode(library)
        try data.write(to: metadataURL, options: .atomic)
    }

    private func prepareDirectories() throws {
        try fileManager.createDirectory(at: baseURL, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: imagesURL, withIntermediateDirectories: true)
    }

    private func nextSortOrder() -> Int {
        (library.images.map(\.sortOrder).max() ?? -1) + 1
    }

    private func clampedIndex(_ index: Int) -> Int {
        clampedIndex(index, count: library.images.count)
    }

    private func clampedIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index, 0), count - 1)
    }

    private func deleteImagesMissingFromLibrary() throws {
        let validFilenames = Set(library.images.map(\.filename))
        let existingURLs = try fileManager.contentsOfDirectory(
            at: imagesURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )

        for url in existingURLs where !validFilenames.contains(url.lastPathComponent) {
            try? fileManager.removeItem(at: url)
        }
    }
}
