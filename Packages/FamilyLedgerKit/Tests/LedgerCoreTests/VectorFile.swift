import Foundation

/// Reads the JSON files in `Vectors`, which a later Android app has to pass as well.
/// `docs/DATA-CONTRACT.md` describes their format.
enum VectorFile {
    static func load<Content: Decodable>(_ name: String, as type: Content.Type = Content.self) throws -> Content {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Vectors") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "Vectors/\(name).json"])
        }
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }
}
