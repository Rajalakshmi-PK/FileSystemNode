import Foundation

// MARK: - Constants

/// Configuration constants for FileSystemNode
enum FileSystemConstants {
    static let maxPathLength = 1024
    static let maxComponentLength = 255
    static let reservedNames = [".", "..", "CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"]
}

/// Errors that can occur during FileSystemNode parsing
///
/// This enum represents all possible parsing errors that can occur when creating a `FileSystemNode`.
/// Each error provides detailed information about what went wrong and where.
public enum FileSystemNodeError: Error, LocalizedError {
    case missingDelimiter
    case insufficientPathComponents
    case parsingError(stage: String, problematicContent: String, position: Int)
    case securityViolation(reason: String)
    case pathTooLong(maxLength: Int, actualLength: Int)
    case invalidCharacters(characters: String)
    case malformedBraces(reason: String)
    case unicodeSecurityViolation(reason: String)
    
    public var errorDescription: String? {
        switch self {
        case .missingDelimiter:
            return "Path must start with delimiter character '/'"
        case .insufficientPathComponents:
            return "Path must contain at least 2 path components"
        case .parsingError(let stage, let content, let position):
            return "Parsing failed at \(stage): '\(content)' at position \(position)"
        case .securityViolation(let reason):
            return "Security violation: \(reason)"
        case .pathTooLong(let maxLength, let actualLength):
            return "Path too long: \(actualLength) characters (maximum: \(maxLength))"
        case .invalidCharacters(let characters):
            return "Invalid characters in path: \(characters)"
        case .malformedBraces(let reason):
            return "Malformed braces: \(reason)"
        case .unicodeSecurityViolation(let reason):
            return "Unicode security violation: \(reason)"
        }
    }
}

/// A structured representation of filesystem paths with support for alternative data streams and extended attributes.
///
/// `FileSystemNode` provides a robust way to parse and manipulate complex filesystem paths that include:
/// - Standard path components (`/Users/Documents/file.txt`)
/// - Alternative Data Streams (`:stream1|stream2`)
/// - Extended Attributes (`?{key:value}|{name:test}`)
///
/// The parser is brace-aware, meaning it won't incorrectly split on colons or other delimiters inside `{key:value}` pairs.
///
/// ## Example Usage
/// ```swift
/// let node = try FileSystemNode.parse("/Users/file.txt:backup?{encrypted:true}")
/// print(node.fileName)                    // "file.txt"
/// print(node.alternativeDataStreams)      // ["backup"]
/// print(node.extendedAttributes)          // ["{encrypted:true}"]
/// ```
///
/// ## Thread Safety
/// `FileSystemNode` is immutable and thread-safe. All instances can be safely shared across threads.
///
/// ## Performance
/// - Parsing: O(n) where n is input length
/// - Comparison: O(1) with cached case-insensitive optimization
/// - Memory: Efficient with copy-on-write semantics
public struct FileSystemNode {
    /// The path components (e.g., ["Users", "Documents", "file.txt"])
    public let pathComponents: [String]
    
    /// Alternative data streams (items after ':' character)
    public let alternativeDataStreams: [String]
    
    /// Extended attributes (items after '?' character)
    public let extendedAttributes: [String]
    
    /// The original input string used to create this node
    public let originalInput: String
    
    /// Cached lowercase representations for efficient comparison
    private let _lowercasedPathComponents: [String]
    private let _lowercasedStreams: [String] 
    private let _lowercasedAttributes: [String]
    
    /// Initialize a FileSystemNode with individual components.
    ///
    /// - Parameters:
    ///   - pathComponents: The filesystem path components (e.g., ["Users", "Documents", "file.txt"])
    ///   - alternativeDataStreams: Alternative data streams (items after `:` character)
    ///   - extendedAttributes: Extended attributes (items after `?` character)
    ///   - originalInput: The original input string used to create this node
    public init(pathComponents: [String], alternativeDataStreams: [String] = [], extendedAttributes: [String] = [], originalInput: String = "") {
        self.pathComponents = pathComponents
        self.alternativeDataStreams = alternativeDataStreams
        self.extendedAttributes = extendedAttributes
        self.originalInput = originalInput
        
        // Cache lowercase representations for efficient comparison
        self._lowercasedPathComponents = pathComponents.map { $0.lowercased() }
        self._lowercasedStreams = alternativeDataStreams.map { $0.lowercased() }
        self._lowercasedAttributes = extendedAttributes.map { $0.lowercased() }
    }
    
    /// Parse a filesystem path string into a FileSystemNode.
    ///
    /// This method handles complex filesystem paths with alternative data streams and extended attributes.
    /// The parser is brace-aware, so colons inside `{key:value}` pairs are handled correctly.
    /// Includes security validation to prevent path traversal attacks and other malicious input.
    ///
    /// ## Supported Formats
    /// - Simple paths: `/Users/Documents/file.txt`
    /// - With streams: `/Users/file.txt:backup|metadata`
    /// - With attributes: `/Users/file.txt?{encrypted:true}|{size:1024}`
    /// - Combined: `/Users/file.txt:backup?{encrypted:true}`
    /// - Complex attributes: `/Users/config.xml?{url:https://site.com:8080}`
    ///
    /// ## Requirements
    /// - Path must start with `/`
    /// - Must contain at least 2 path components
    /// - Alternative data streams (after `:`) are pipe-delimited
    /// - Extended attributes (after `?`) are pipe-delimited
    /// - Streams must come before attributes if both are present
    ///
    /// ## Security Features
    /// - Prevents path traversal attacks (`../` sequences)
    /// - Validates path length limits
    /// - Checks for invalid characters
    /// - Validates Unicode sequences
    ///
    /// - Parameter input: The path string to parse
    /// - Returns: A parsed FileSystemNode with all components extracted
    /// - Throws: `FileSystemNodeError` if parsing fails with detailed error information
    public static func parse(_ input: String) throws -> FileSystemNode {
        guard !input.isEmpty else {
            throw FileSystemNodeError.parsingError(stage: "input validation", problematicContent: input, position: 0)
        }
        
        // Security validation
        try validatePathSecurity(input)
        
        guard input.hasPrefix("/") else {
            throw FileSystemNodeError.missingDelimiter
        }
        
        let workingString = String(input.dropFirst())
        var pathComponents: [String] = []
        var alternativeDataStreams: [String] = []
        var extendedAttributes: [String] = []
        
        // Find the first unescaped colon and question mark that are not inside braces
        var colonIndex: String.Index? = nil
        var questionIndex: String.Index? = nil
        var braceDepth = 0
        var index = workingString.startIndex
        
        while index < workingString.endIndex {
            let char = workingString[index]
            switch char {
            case "{":
                braceDepth += 1
            case "}":
                braceDepth = max(0, braceDepth - 1)
            case ":" where braceDepth == 0 && colonIndex == nil:
                colonIndex = index
            case "?" where braceDepth == 0 && questionIndex == nil:
                questionIndex = index
            default:
                break
            }
            index = workingString.index(after: index)
        }
        
        // Validate that braces are properly balanced
        guard braceDepth == 0 else {
            throw FileSystemNodeError.malformedBraces(reason: "Unbalanced braces detected - \(braceDepth) unclosed brace(s)")
        }
        
        var pathEndIndex = workingString.endIndex
        
        if let colon = colonIndex, let question = questionIndex {
            if colon > question {
                let colonPosition = workingString.distance(from: workingString.startIndex, to: colon) + 1
                throw FileSystemNodeError.parsingError(
                    stage: "special parts ordering",
                    problematicContent: "':' found after '?'",
                    position: colonPosition
                )
            }
            pathEndIndex = colon
        } else if let colon = colonIndex {
            pathEndIndex = colon
        } else if let question = questionIndex {
            pathEndIndex = question
        }
        
        let pathPortion = String(workingString[..<pathEndIndex])
        pathComponents = pathPortion.split(separator: "/").map(String.init)
        
        guard pathComponents.count >= 2 else {
            throw FileSystemNodeError.insufficientPathComponents
        }
        
        if let colonIndex = colonIndex {
            let streamStartIndex = workingString.index(after: colonIndex)
            var streamEndIndex = workingString.endIndex
            
            if let questionIndex = questionIndex {
                streamEndIndex = questionIndex
            }
            
            let streamPortion = String(workingString[streamStartIndex..<streamEndIndex])
            if !streamPortion.isEmpty {
                alternativeDataStreams = streamPortion.split(separator: "|").map(String.init)
            }
        }
        
        if let questionIndex = questionIndex {
            let attributeStartIndex = workingString.index(after: questionIndex)
            let attributePortion = String(workingString[attributeStartIndex...])
            if !attributePortion.isEmpty {
                extendedAttributes = attributePortion.split(separator: "|").map(String.init)
            }
        }
        
        return FileSystemNode(
            pathComponents: pathComponents,
            alternativeDataStreams: alternativeDataStreams,
            extendedAttributes: extendedAttributes,
            originalInput: input
        )
    }
    
    /// Validates path security to prevent common attack vectors
    /// - Parameter input: The input string to validate
    /// - Throws: FileSystemNodeError for security violations
    private static func validatePathSecurity(_ input: String) throws {
        // Maximum path length check
        if input.count > FileSystemConstants.maxPathLength {
            throw FileSystemNodeError.pathTooLong(maxLength: FileSystemConstants.maxPathLength, actualLength: input.count)
        }
        
        // Path traversal attack prevention
        if input.contains("../") || input.contains("..\\") {
            throw FileSystemNodeError.securityViolation(reason: "Path traversal attempt detected")
        }
        
        // Null byte injection prevention
        if input.contains("\0") {
            throw FileSystemNodeError.securityViolation(reason: "Null byte injection attempt detected")
        }
        
        // Check for invalid characters that could be used maliciously
        let invalidChars = CharacterSet(charactersIn: "\0\r\n")
        if input.rangeOfCharacter(from: invalidChars) != nil {
            let foundChars = String(input.unicodeScalars.filter { invalidChars.contains($0) }.map { Character($0) })
            throw FileSystemNodeError.invalidCharacters(characters: foundChars)
        }
        
        // Validate Unicode normalization to prevent Unicode attacks
        let normalized = input.precomposedStringWithCanonicalMapping
        if normalized != input {
            // Check for potentially dangerous Unicode sequences
            let denormalized = input.decomposedStringWithCanonicalMapping
            if denormalized.count != input.count {
                throw FileSystemNodeError.unicodeSecurityViolation(reason: "Suspicious Unicode normalization detected")
            }
        }
        
        // Check for Unicode control characters and other suspicious sequences
        let controlCharacterSet = CharacterSet.controlCharacters.union(.illegalCharacters)
        if input.rangeOfCharacter(from: controlCharacterSet) != nil {
            throw FileSystemNodeError.unicodeSecurityViolation(reason: "Control or illegal Unicode characters detected")
        }
        
        // Check for excessively long individual components
        let components = input.components(separatedBy: "/")
        for component in components {
            if component.count > FileSystemConstants.maxComponentLength {
                throw FileSystemNodeError.securityViolation(reason: "Individual path component too long: \(component.prefix(50))...")
            }
        }
        
        // Check for reserved names that could cause issues
        for component in components {
            if FileSystemConstants.reservedNames.contains(component.uppercased()) {
                throw FileSystemNodeError.securityViolation(reason: "Reserved name used: \(component)")
            }
        }
    }
}

// MARK: - Protocol Conformances

extension FileSystemNode: Equatable {
    public static func == (lhs: FileSystemNode, rhs: FileSystemNode) -> Bool {
        return lhs._lowercasedPathComponents == rhs._lowercasedPathComponents &&
               lhs._lowercasedStreams == rhs._lowercasedStreams &&
               lhs._lowercasedAttributes == rhs._lowercasedAttributes
    }
}

extension FileSystemNode: Comparable {
    public static func < (lhs: FileSystemNode, rhs: FileSystemNode) -> Bool {
        let lhsPath = lhs._lowercasedPathComponents.joined(separator: "/")
        let rhsPath = rhs._lowercasedPathComponents.joined(separator: "/")
        return lhsPath < rhsPath
    }
}

extension FileSystemNode: CustomStringConvertible {
    public var description: String {
        var result = "/" + pathComponents.joined(separator: "/")
        
        if !alternativeDataStreams.isEmpty {
            result += ":" + alternativeDataStreams.joined(separator: "|")
        }
        
        if !extendedAttributes.isEmpty {
            result += "?" + extendedAttributes.joined(separator: "|")
        }
        
        return result
    }
}

extension FileSystemNode: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(_lowercasedPathComponents)
        hasher.combine(_lowercasedStreams)
        hasher.combine(_lowercasedAttributes)
    }
}

// MARK: - Utility Methods

extension FileSystemNode {
    /// Returns the plain filesystem path without special parts.
    ///
    /// This method reconstructs the basic filesystem path by joining the path components,
    /// excluding alternative data streams and extended attributes.
    ///
    /// - Returns: A string representing the plain path (e.g., "/Users/Documents/file.txt")
    public func plainPath() -> String {
        return "/" + pathComponents.joined(separator: "/")
    }
    
    /// Returns a lowercase representation of the node.
    ///
    /// Creates a new FileSystemNode with all string components converted to lowercase.
    /// Useful for case-insensitive operations and comparisons.
    ///
    /// - Returns: A new FileSystemNode with all components in lowercase
    public func lowercaseRepresentation() -> FileSystemNode {
        return FileSystemNode(
            pathComponents: pathComponents.map { $0.lowercased() },
            alternativeDataStreams: alternativeDataStreams.map { $0.lowercased() },
            extendedAttributes: extendedAttributes.map { $0.lowercased() },
            originalInput: originalInput.lowercased()
        )
    }
    
    /// Returns a Unicode normalized representation.
    ///
    /// Normalizes all string components using Unicode normalization forms.
    /// This is important for consistent comparison of paths containing non-ASCII characters.
    ///
    /// - Parameter nfc: If `true`, uses NFC (Canonical Composition). If `false`, uses NFD (Canonical Decomposition)
    /// - Returns: A new FileSystemNode with Unicode-normalized components
    public func normalizedRepresentation(nfc: Bool = true) -> FileSystemNode {
        let normalizeString = { (str: String) -> String in
            if nfc {
                return str.precomposedStringWithCanonicalMapping
            } else {
                return str.decomposedStringWithCanonicalMapping
            }
        }
        
        return FileSystemNode(
            pathComponents: pathComponents.map(normalizeString),
            alternativeDataStreams: alternativeDataStreams.map(normalizeString),
            extendedAttributes: extendedAttributes.map(normalizeString),
            originalInput: normalizeString(originalInput)
        )
    }
    
    /// Returns a node without alternative data streams or extended attributes.
    ///
    /// Creates a clean version of the node containing only the basic filesystem path.
    /// Useful for operations that need to work with the underlying file without metadata.
    ///
    /// - Returns: A new FileSystemNode with only path components, no streams or attributes
    public func withoutSpecialParts() -> FileSystemNode {
        return FileSystemNode(
            pathComponents: pathComponents,
            alternativeDataStreams: [],
            extendedAttributes: [],
            originalInput: plainPath()
        )
    }
    
    /// Converts to a Foundation URL.
    ///
    /// Creates a file URL from the plain path (without streams or attributes).
    /// Returns `nil` if the path cannot be converted to a valid URL.
    ///
    /// - Returns: A `URL` representing the filesystem path, or `nil` if conversion fails
    public func toURL() -> URL? {
        return URL(fileURLWithPath: plainPath())
    }
    
    /// Returns the file name (last path component).
    ///
    /// Extracts the filename from the path components. For `/Users/Documents/report.pdf`,
    /// this returns `"report.pdf"`.
    ///
    /// - Returns: The filename as a string, or `nil` if no path components exist
    public var fileName: String? {
        return pathComponents.last
    }
    
    /// Returns the file extension.
    ///
    /// Extracts the file extension from the filename. For `report.pdf`, this returns `"pdf"`.
    /// Returns `nil` if there's no filename or no extension.
    ///
    /// - Returns: The file extension as a string, or `nil` if no extension exists
    public var fileExtension: String? {
        guard let fileName = fileName,
              let dotIndex = fileName.lastIndex(of: ".") else {
            return nil
        }
        return String(fileName[fileName.index(after: dotIndex)...])
    }
    
    /// Returns the parent directory path.
    ///
    /// Creates a new FileSystemNode representing the parent directory by removing the last path component.
    /// For `/Users/Documents/file.txt`, this returns a node for `/Users/Documents`.
    ///
    /// - Returns: A new FileSystemNode for the parent directory, or `nil` if this is already a root-level path
    public var parentPath: FileSystemNode? {
        guard pathComponents.count >= 2 else { return nil }
        let parentComponents = Array(pathComponents.dropLast())
        guard !parentComponents.isEmpty else { return nil }
        return FileSystemNode(
            pathComponents: parentComponents,
            alternativeDataStreams: [],
            extendedAttributes: [],
            originalInput: "/" + parentComponents.joined(separator: "/")
        )
    }
}

// MARK: - Codable Support

extension FileSystemNode: Codable {
    enum CodingKeys: String, CodingKey {
        case pathComponents
        case alternativeDataStreams
        case extendedAttributes
        case originalInput
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let pathComponents = try container.decode([String].self, forKey: .pathComponents)
        let alternativeDataStreams = try container.decode([String].self, forKey: .alternativeDataStreams)
        let extendedAttributes = try container.decode([String].self, forKey: .extendedAttributes)
        let originalInput = try container.decode(String.self, forKey: .originalInput)
        
        self.init(
            pathComponents: pathComponents,
            alternativeDataStreams: alternativeDataStreams,
            extendedAttributes: extendedAttributes,
            originalInput: originalInput
        )
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(pathComponents, forKey: .pathComponents)
        try container.encode(alternativeDataStreams, forKey: .alternativeDataStreams)
        try container.encode(extendedAttributes, forKey: .extendedAttributes)
        try container.encode(originalInput, forKey: .originalInput)
    }
}