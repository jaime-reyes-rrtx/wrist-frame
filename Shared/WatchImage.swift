import Foundation
import CoreGraphics

struct WatchImage: Codable, Identifiable, Hashable {
    let id: UUID
    var filename: String
    var createdAt: Date
    var sortOrder: Int
}

struct WatchImageLibrary: Codable {
    var images: [WatchImage]
    var lastSelectedIndex: Int

    static let empty = WatchImageLibrary(images: [], lastSelectedIndex: 0)
}

enum WatchFrameConstants {
    static let targetPixelSize = CGSize(width: 410, height: 502)
    static let appGroupIdentifier = "group.io.sandybrook.WristFrame"
    static let sharedInboxDirectoryName = "ImportInbox"
}
