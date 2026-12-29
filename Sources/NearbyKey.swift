import CryptoKit
import Foundation

/// The secret shared by Macs that may see each other's readings. Whoever has it, belongs.
///
/// It's always random, never a password someone made up: the handshake it's used in would let
/// an eavesdropper guess a weak one offline.
///
/// Prototype: the user copies it between Macs by hand and it's kept in a file only they can read.
/// iCloud Keychain should take over both.
struct NearbyKey: Equatable, Sendable {
    private static let prefix = "cpubar-key:"
    private static let byteCount = 32

    let data: Data

    init() {
        data = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
    }

    /// The form in which the key travels through the clipboard and is stored.
    var text: String { Self.prefix + data.base64EncodedString() }

    init?(text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix(Self.prefix),
              let data = Data(base64Encoded: String(text.dropFirst(Self.prefix.count))),
              data.count == Self.byteCount
        else { return nil }
        self.data = data
    }

    // MARK: Storage

    private static var fileURL: URL {
        URL.applicationSupportDirectory.appending(components: "CPUBar", "nearby.key")
    }

    static func load() -> NearbyKey? {
        (try? String(contentsOf: fileURL, encoding: .utf8)).flatMap(NearbyKey.init(text:))
    }

    func save() throws {
        let url = Self.fileURL
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard FileManager.default.createFile(
            atPath: url.path, contents: Data(text.utf8), attributes: [.posixPermissions: 0o600]
        ) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func delete() throws {
        do {
            try FileManager.default.removeItem(at: fileURL)
        } catch CocoaError.fileNoSuchFile {}
    }
}
