import Foundation

actor DiskUsageCache {
    private struct Entry {
        let sizeBytes: Int64
        let modifiedAt: Date?
    }

    private var entries: [String: Entry] = [:]

    func size(forPath path: String, modifiedAt: Date?, forceRefresh: Bool = false) async -> Int64 {
        let key = URL(fileURLWithPath: path).standardizedFileURL.path
        if !forceRefresh, let cached = entries[key], cached.modifiedAt == modifiedAt {
            return cached.sizeBytes
        }

        let computed = await DiskUsageCalculator.directorySize(atPath: key)
        entries[key] = Entry(sizeBytes: computed, modifiedAt: modifiedAt)
        return computed
    }

    func invalidate(path: String) {
        let key = URL(fileURLWithPath: path).standardizedFileURL.path
        entries.removeValue(forKey: key)
    }

    func clear() {
        entries.removeAll()
    }
}

enum DiskUsageCalculator {
    /// Computes allocated disk size for a directory using `FileManager.enumerator`,
    /// without following symbolic links.
    static func directorySize(atPath path: String) async -> Int64 {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let total = directorySizeSynchronously(atPath: path)
                continuation.resume(returning: total)
            }
        }
    }

    static func directorySizeSynchronously(atPath path: String) -> Int64 {
        let fm = FileManager()
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
            return 0
        }

        let keys: Set<URLResourceKey> = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey,
        ]

        let rootURL = URL(fileURLWithPath: path, isDirectory: true)
        guard let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: Array(keys),
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: keys) else {
                continue
            }
            if values.isSymbolicLink == true {
                continue
            }
            if values.isRegularFile == true {
                if let allocated = values.totalFileAllocatedSize {
                    total += Int64(allocated)
                } else if let allocated = values.fileAllocatedSize {
                    total += Int64(allocated)
                } else if let size = values.fileSize {
                    total += Int64(size)
                }
            }
        }
        return total
    }

    /// Returns the volume's available capacity for important usage in bytes.
    static func volumeAvailableCapacityForImportantUsage(atPath path: String = NSHomeDirectory()) -> Int64? {
        let url = URL(fileURLWithPath: path)
        guard let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]) else {
            return nil
        }
        return values.volumeAvailableCapacityForImportantUsage
    }

    /// Total size of the volume in bytes.
    static func volumeTotalCapacity(atPath path: String = NSHomeDirectory()) -> Int64? {
        let url = URL(fileURLWithPath: path)
        guard let values = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey]) else { return nil }
        return values.volumeTotalCapacity.map(Int64.init)
    }
}
