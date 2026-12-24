import Compression
import Foundation

public enum Chunker {
    /// Splits text into overlapping parts that end at a paragraph, sentence or word
    /// where possible. Offsets count characters in the original text.
    public static func split(_ text: String, size: Int = 1_000, overlap: Int = 150) -> [IndexedChunk] {
        let characters = Array(text)
        var chunks: [IndexedChunk] = []
        var start = 0
        while start < characters.count {
            var end = min(start + size, characters.count)
            if end < characters.count {
                let window = (start + size / 2)..<end
                end = window.last { characters[$0].isNewline }.map { $0 + 1 }
                    ?? window.last { ".!?".contains(characters[$0]) && characters[$0 + 1].isWhitespace }.map { $0 + 1 }
                    ?? window.last { characters[$0].isWhitespace }.map { $0 + 1 }
                    ?? end
            }
            let part = String(characters[start..<end])
            if !part.allSatisfy(\.isWhitespace) {
                chunks.append(IndexedChunk(
                    text: part.trimmingCharacters(in: .whitespacesAndNewlines), offset: start))
            }
            if end == characters.count { break }
            start = max(end - overlap, start + 1)
        }
        return chunks
    }
}

public enum ExtractionError: Error, LocalizedError, Equatable {
    case unsupported(String)
    case unreadable
    case tooLarge

    public var errorDescription: String? {
        switch self {
        case .unsupported(let type): "“\(type)” files aren’t supported."
        case .unreadable: "The file’s text can’t be read."
        case .tooLarge: "The file is too large to read."
        }
    }
}

/// Reads the text of a Word document. A .docx file is a ZIP archive, and only its
/// main XML part is decompressed: nothing in the file is run or written to disk.
public enum WordDocument {
    static let maximumSize = 50_000_000

    public static func text(from data: Data) throws -> String {
        let xml = try entry("word/document.xml", in: [UInt8](data))
        let reader = Reader()
        let parser = XMLParser(data: Data(xml))
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        guard parser.parse() else { throw ExtractionError.unreadable }
        return reader.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var text = ""
        private var isInText = false

        func parser(
            _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
            qualifiedName: String?, attributes: [String: String]
        ) {
            switch name {
            case "w:t": isInText = true
            case "w:tab": text += "\t"
            case "w:br", "w:cr": text += "\n"
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "w:t" { isInText = false }
            if name == "w:p" { text += "\n" }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if isInText { text += string }
        }
    }

    /// Finds one entry through the ZIP central directory.
    private static func entry(_ name: String, in bytes: [UInt8]) throws -> [UInt8] {
        func number(_ offset: Int, _ length: Int) throws -> Int {
            guard offset >= 0, offset + length <= bytes.count else { throw ExtractionError.unreadable }
            return (0..<length).reduce(0) { $0 | Int(bytes[offset + $1]) << (8 * $1) }
        }
        guard bytes.count > 22 else { throw ExtractionError.unreadable }
        let earliest = max(0, bytes.count - 65_557)
        guard let end = try stride(from: bytes.count - 22, through: earliest, by: -1)
            .first(where: { try number($0, 4) == 0x0605_4B50 })
        else { throw ExtractionError.unreadable }

        var offset = try number(end + 16, 4)
        for _ in 0..<(try number(end + 10, 2)) {
            guard try number(offset, 4) == 0x0201_4B50 else { throw ExtractionError.unreadable }
            let nameLength = try number(offset + 28, 2)
            let next = offset + 46 + nameLength + (try number(offset + 30, 2)) + (try number(offset + 32, 2))
            guard offset + 46 + nameLength <= bytes.count else { throw ExtractionError.unreadable }
            if String(decoding: bytes[(offset + 46)..<(offset + 46 + nameLength)], as: UTF8.self) == name {
                let method = try number(offset + 10, 2)
                let compressed = try number(offset + 20, 4)
                let size = try number(offset + 24, 4)
                let header = try number(offset + 42, 4)
                guard size <= maximumSize else { throw ExtractionError.tooLarge }
                let start = header + 30 + (try number(header + 26, 2)) + (try number(header + 28, 2))
                guard start + compressed <= bytes.count else { throw ExtractionError.unreadable }
                let content = Array(bytes[start..<(start + compressed)])
                switch method {
                case 0: return content
                case 8: return try inflate(content, size: size)
                default: throw ExtractionError.unreadable
                }
            }
            offset = next
        }
        throw ExtractionError.unreadable
    }

    private static func inflate(_ bytes: [UInt8], size: Int) throws -> [UInt8] {
        guard size > 0 else { return [] }
        let result = [UInt8](unsafeUninitializedCapacity: size) { buffer, count in
            count = compression_decode_buffer(
                buffer.baseAddress!, size, bytes, bytes.count, nil, COMPRESSION_ZLIB)
        }
        guard result.count == size else { throw ExtractionError.unreadable }
        return result
    }
}
