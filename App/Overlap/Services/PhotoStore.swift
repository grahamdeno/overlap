import UIKit

/// People's pictures, picked by Graham from Photos. Saved only on this iPhone as small JPEGs,
/// one file per person, next to people.json. Never sent anywhere.
@MainActor
enum PhotoStore {
    private static var cache: [UUID: UIImage] = [:]
    private static var missing: Set<UUID> = []

    private static var folder: URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                 appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Photos", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func url(_ id: UUID) -> URL {
        folder.appendingPathComponent("\(id.uuidString).jpg")
    }

    static func image(for id: UUID) -> UIImage? {
        if let hit = cache[id] { return hit }
        if missing.contains(id) { return nil }
        guard let data = try? Data(contentsOf: url(id)), let img = UIImage(data: data) else {
            missing.insert(id)
            return nil
        }
        cache[id] = img
        return img
    }

    /// Crops to a square, shrinks to 240 points and saves. Returns false if the data isn't an image.
    @discardableResult
    static func save(_ data: Data, for id: UUID) -> Bool {
        guard let source = UIImage(data: data) else { return false }
        let side = min(source.size.width, source.size.height)
        let target = CGSize(width: 240, height: 240)
        let renderer = UIGraphicsImageRenderer(size: target)
        let square = renderer.image { _ in
            let scale = target.width / side
            let drawn = CGSize(width: source.size.width * scale, height: source.size.height * scale)
            source.draw(in: CGRect(x: (target.width - drawn.width) / 2, y: (target.height - drawn.height) / 2,
                                   width: drawn.width, height: drawn.height))
        }
        guard let jpeg = square.jpegData(compressionQuality: 0.8) else { return false }
        do {
            try jpeg.write(to: url(id), options: [.atomic, .completeFileProtection])
        } catch {
            return false
        }
        cache[id] = square
        missing.remove(id)
        return true
    }

    static func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: url(id))
        cache[id] = nil
        missing.insert(id)
    }
}
