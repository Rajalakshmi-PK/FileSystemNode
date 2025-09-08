import XCTest
@testable import FileSystemNode

final class FileSystemNodeTests: XCTestCase {
    
    func testBasicPathParsing() throws {
        let node = try FileSystemNode.parse("/Users/Documents/file.txt")
        
        XCTAssertEqual(node.pathComponents, ["Users", "Documents", "file.txt"])
        XCTAssertEqual(node.alternativeDataStreams, [])
        XCTAssertEqual(node.extendedAttributes, [])
        XCTAssertEqual(node.fileName, "file.txt")
        XCTAssertEqual(node.fileExtension, "txt")
    }
    
    func testAlternativeDataStreams() throws {
        let node = try FileSystemNode.parse("/Users/file.docx:metadata|backup")
        
        XCTAssertEqual(node.pathComponents, ["Users", "file.docx"])
        XCTAssertEqual(node.alternativeDataStreams, ["metadata", "backup"])
        XCTAssertEqual(node.extendedAttributes, [])
    }
    
    func testExtendedAttributes() throws {
        let node = try FileSystemNode.parse("/Users/file.txt?{encrypted:true}|{owner:admin}")
        
        XCTAssertEqual(node.pathComponents, ["Users", "file.txt"])
        XCTAssertEqual(node.alternativeDataStreams, [])
        XCTAssertEqual(node.extendedAttributes, ["{encrypted:true}", "{owner:admin}"])
    }
    
    func testComplexPath() throws {
        let node = try FileSystemNode.parse("/Users/Documents/report.pdf:backup|metadata?{size:1024}|{created:2023}")
        
        XCTAssertEqual(node.pathComponents, ["Users", "Documents", "report.pdf"])
        XCTAssertEqual(node.alternativeDataStreams, ["backup", "metadata"])
        XCTAssertEqual(node.extendedAttributes, ["{size:1024}", "{created:2023}"])
    }
    
    func testInvalidInput() {
        XCTAssertThrowsError(try FileSystemNode.parse("Users/file.txt")) { error in
            XCTAssertEqual(error as? FileSystemNodeError, .missingDelimiter)
        }
        
        XCTAssertThrowsError(try FileSystemNode.parse("/file.txt")) { error in
            XCTAssertEqual(error as? FileSystemNodeError, .insufficientPathComponents)
        }
    }
    
    func testEquality() throws {
        let node1 = try FileSystemNode.parse("/Users/FILE.txt")
        let node2 = try FileSystemNode.parse("/users/file.TXT")
        let node3 = try FileSystemNode.parse("/Users/other.txt")
        
        XCTAssertEqual(node1, node2) // Case insensitive
        XCTAssertNotEqual(node1, node3)
    }
    
    func testUtilityMethods() throws {
        let node = try FileSystemNode.parse("/Users/Documents/File.PDF:backup?{size:1024}")
        
        XCTAssertEqual(node.plainPath(), "/Users/Documents/File.PDF")
        XCTAssertEqual(node.fileName, "File.PDF")
        XCTAssertEqual(node.fileExtension, "PDF")
        
        let parent = node.parentPath
        XCTAssertNotNil(parent)
        XCTAssertEqual(parent?.pathComponents, ["Users", "Documents"])
    }
    
    func testHashable() throws {
        let node1 = try FileSystemNode.parse("/Users/file.txt")
        let node2 = try FileSystemNode.parse("/USERS/FILE.TXT")
        
        var set = Set<FileSystemNode>()
        set.insert(node1)
        set.insert(node2)
        
        XCTAssertEqual(set.count, 1) // Should be treated as same due to case insensitivity
    }
    
    func testBraceValidation() {
        // Test brace balance validation - these should fail with malformed braces error
        let malformedBraceTests = [
            "/Users/file.txt?{unclosed",
            "/Users/file.txt?{nested{but}unclosed",
            "/Users/file.txt?{{double}open"
        ]
        
        for testPath in malformedBraceTests {
            XCTAssertThrowsError(try FileSystemNode.parse(testPath)) { error in
                if case FileSystemNodeError.malformedBraces = error {
                    // Expected error type
                } else {
                    XCTFail("Expected malformedBraces error for: \(testPath), got: \(error)")
                }
            }
        }
        
        // These should parse successfully (malformed but still parseable)
        let parseableTests = [
            "/Users/file.txt?unopened}", // No opening brace, parsed as attribute
            "/Users/file.txt?{key:value}extra}" // Extra closing brace after valid content
        ]
        
        for testPath in parseableTests {
            XCTAssertNoThrow(try FileSystemNode.parse(testPath), "Should parse successfully: \(testPath)")
        }
    }
    
    func testEmptyStreamsAndAttributes() throws {
        // Test empty streams and attributes
        let emptyTests = [
            "/Users/file.txt:", // Empty stream
            "/Users/file.txt?", // Empty attribute
            "/Users/file.txt:?", // Empty stream followed by empty attribute
            "/Users/file.txt:stream?", // Stream followed by empty attribute
            "/Users/file.txt:?{attr:value}" // Empty stream followed by attribute
        ]
        
        for testPath in emptyTests {
            let node = try FileSystemNode.parse(testPath)
            XCTAssertEqual(node.plainPath(), "/Users/file.txt", "Plain path should be correct for: \(testPath)")
        }
    }
    
    func testParentPathEdgeCases() throws {
        // Test parent path calculation with various edge cases
        let node1 = try FileSystemNode.parse("/Users/file.txt") // 2 components
        let parent1 = node1.parentPath
        XCTAssertNotNil(parent1, "Should have parent for 2-component path")
        XCTAssertEqual(parent1?.pathComponents, ["Users"])
        
        // Test that single component paths fail during parsing
        XCTAssertThrowsError(try FileSystemNode.parse("/file.txt")) { error in
            XCTAssertEqual(error as? FileSystemNodeError, .insufficientPathComponents)
        }
        
        let node3 = try FileSystemNode.parse("/Users/Documents/file.txt") // 3 components
        let parent3 = node3.parentPath
        XCTAssertNotNil(parent3)
        XCTAssertEqual(parent3?.pathComponents, ["Users", "Documents"])
    }
    
    func testUnicodeSecurityValidation() {
        // Test Unicode security validation
        let suspiciousUnicodeTests = [
            "/Users/file\u{202E}txt.exe", // Right-to-left override attack
            "/Users/file\u{0000}.txt", // Null character
            "/Users/file\u{FEFF}.txt", // BOM character
            "/Users/file\u{200B}.txt" // Zero-width space
        ]
        
        for testPath in suspiciousUnicodeTests {
            XCTAssertThrowsError(try FileSystemNode.parse(testPath)) { error in
                XCTAssertTrue(error is FileSystemNodeError, "Should throw FileSystemNodeError for suspicious Unicode: \(testPath)")
            }
        }
    }
    
    func testCodable() throws {
        let original = try FileSystemNode.parse("/Users/file.txt:stream?{attr:value}")
        
        let encoder = JSONEncoder()
        let data = try encoder.encode(original)
        
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(FileSystemNode.self, from: data)
        
        XCTAssertEqual(original.pathComponents, decoded.pathComponents)
        XCTAssertEqual(original.alternativeDataStreams, decoded.alternativeDataStreams)
        XCTAssertEqual(original.extendedAttributes, decoded.extendedAttributes)
    }
    
    // MARK: - Edge Cases and Special Characters Tests
    
    func testSpecialCharacters() throws {
        // Test various special characters in filenames
        let specialCharTests = [
            "/Users/Documents/file with spaces.txt",
            "/Users/Documents/file-with-hyphens.txt",
            "/Users/Documents/file_with_underscores.txt",
            "/Users/Documents/file.with.dots.txt",
            "/Users/Documents/file(with)parentheses.txt",
            "/Users/Documents/file[with]brackets.txt",
            "/Users/Documents/file&with&ampersands.txt",
            "/Users/Documents/file%20with%20encoded.txt",
            "/Users/Documents/file+with+plus.txt"
        ]
        
        for testPath in specialCharTests {
            let node = try FileSystemNode.parse(testPath)
            XCTAssertEqual(node.plainPath(), testPath, "Failed to parse path with special characters: \(testPath)")
        }
    }
    
    func testUnicodeCharacters() throws {
        // Test Unicode characters in paths
        let unicodeTests = [
            "/Users/Documents/tëst.txt", // Latin characters with diacritics
            "/Users/Documents/测试文件.txt", // Chinese characters
            "/Users/Documents/файл.txt", // Cyrillic characters
            "/Users/Documents/📄документ.txt", // Emoji and mixed scripts
            "/Users/Documents/café résumé.pdf" // Mixed accented characters
        ]
        
        for testPath in unicodeTests {
            let node = try FileSystemNode.parse(testPath)
            XCTAssertEqual(node.plainPath(), testPath, "Failed to parse Unicode path: \(testPath)")
        }
    }
    
    func testNetworkPathFormats() {
        // Test network-like paths (these should be parsed as regular paths)
        let networkTests = [
            "/Volumes/server/share/file.txt", // SMB mount point
            "/Network/Servers/fileserver/data.xml", // Network server path
            "/tmp/.Trash-1000/file.tmp", // Hidden system directories
            "/Applications/Utilities/Directory Utility.app/Contents/Info.plist" // Long app bundle path
        ]
        
        for testPath in networkTests {
            do {
                let node = try FileSystemNode.parse(testPath)
                XCTAssertEqual(node.plainPath(), testPath, "Network-style path should parse normally: \(testPath)")
            } catch {
                XCTFail("Network-style path should parse successfully: \(testPath), error: \(error)")
            }
        }
    }
    
    func testSecurityValidation() {
        // Test security validation catches malicious inputs
        let maliciousInputs = [
            "/Users/../etc/passwd", // Path traversal
            "/Users/file\0.txt", // Null byte injection
            "/Users/file\r\n.txt", // CRLF injection
            String(repeating: "/a", count: 600) // Overly long path
        ]
        
        for maliciousInput in maliciousInputs {
            XCTAssertThrowsError(try FileSystemNode.parse(maliciousInput)) { error in
                XCTAssertTrue(error is FileSystemNodeError, "Should throw FileSystemNodeError for malicious input: \(maliciousInput)")
            }
        }
    }
    
    func testReservedNames() {
        // Test reserved system names
        let reservedNames = [
            "/Users/CON/file.txt", // Windows reserved name (should fail)
            "/Users/PRN/file.txt", // Printer reserved name
            "/Users/AUX/file.txt", // Auxiliary reserved name
            "/Users/NUL/file.txt"  // Null device reserved name
        ]
        
        for reservedPath in reservedNames {
            XCTAssertThrowsError(try FileSystemNode.parse(reservedPath)) { error in
                if case FileSystemNodeError.securityViolation(let reason) = error {
                    XCTAssertTrue(reason.contains("Reserved name"), "Should detect reserved name: \(reservedPath)")
                } else {
                    XCTFail("Should throw security violation for reserved name: \(reservedPath)")
                }
            }
        }
    }
    
    func testExtremeLengthComponents() {
        // Test extremely long path components
        let longComponent = String(repeating: "a", count: 300)
        let longPath = "/Users/\(longComponent)/file.txt"
        
        XCTAssertThrowsError(try FileSystemNode.parse(longPath)) { error in
            if case FileSystemNodeError.securityViolation(let reason) = error {
                XCTAssertTrue(reason.contains("component too long"), "Should detect overly long component")
            } else {
                XCTFail("Should throw security violation for long component")
            }
        }
    }
    
    func testComplexAttributeEdgeCases() throws {
        // Test edge cases in extended attributes parsing
        let edgeCases = [
            "/Users/file.txt?{empty:}", // Empty attribute value
            "/Users/file.txt?{nested:{inner:value}}", // Nested braces
            "/Users/file.txt?{url:https://example.com:8080/path?param=value}", // URL with multiple colons and question marks
            "/Users/file.txt?{json:[{\"key\":\"value\"},{\"key2\":\"value2\"}]}", // JSON array
            "/Users/file.txt?{unicode:测试值}", // Unicode in attribute values
            "/Users/file.txt?{special:value|with|pipes}" // Pipes within attribute values
        ]
        
        for testPath in edgeCases {
            let node = try FileSystemNode.parse(testPath)
            XCTAssertFalse(node.extendedAttributes.isEmpty, "Should parse extended attributes from: \(testPath)")
            XCTAssertEqual(node.plainPath(), testPath.components(separatedBy: "?")[0], "Should extract correct plain path from: \(testPath)")
        }
    }
    
    func testStreamAndAttributeCombinations() throws {
        // Test complex combinations of streams and attributes
        let combinations = [
            "/Users/file.txt:stream1|stream2?{attr1:val1}|{attr2:val2}", // Multiple streams and attributes
            "/Users/file.txt:backup?{compressed:true}|{encrypted:aes256}|{size:1024}", // Realistic backup scenario
            "/Users/config.json:original|modified?{version:1.0}|{author:system}|{timestamp:2023-01-01}" // Configuration file tracking
        ]
        
        for testPath in combinations {
            let node = try FileSystemNode.parse(testPath)
            XCTAssertFalse(node.alternativeDataStreams.isEmpty, "Should have streams in: \(testPath)")
            XCTAssertFalse(node.extendedAttributes.isEmpty, "Should have attributes in: \(testPath)")
        }
    }
    
    func testCaseInsensitiveComparison() throws {
        // Test case-insensitive comparison with complex paths
        let node1 = try FileSystemNode.parse("/Users/DOCUMENTS/File.PDF:BACKUP?{ENCRYPTED:TRUE}")
        let node2 = try FileSystemNode.parse("/users/documents/file.pdf:backup?{encrypted:true}")
        let node3 = try FileSystemNode.parse("/Users/Documents/File.pdf:Backup?{Encrypted:True}")
        
        XCTAssertEqual(node1, node2, "Should be equal (case insensitive)")
        XCTAssertEqual(node1, node3, "Should be equal (mixed case)")
        XCTAssertEqual(node2, node3, "Should be equal (all variations)")
    }
    
    func testPerformanceWithComplexPaths() throws {
        // Test performance doesn't degrade significantly with complex paths
        let complexPaths = (0..<1000).map { i in
            "/Users/Documents/folder\(i)/subfolder\(i)/file\(i).txt:stream\(i)|backup\(i)?{id:\(i)}|{created:2023-01-01}|{size:\(i * 1024)}"
        }
        
        let startTime = CFAbsoluteTimeGetCurrent()
        var parsedNodes: [FileSystemNode] = []
        
        for path in complexPaths {
            if let node = try? FileSystemNode.parse(path) {
                parsedNodes.append(node)
            }
        }
        
        let endTime = CFAbsoluteTimeGetCurrent()
        let totalTime = endTime - startTime
        
        XCTAssertEqual(parsedNodes.count, 1000, "Should successfully parse all complex paths")
        XCTAssertLessThan(totalTime, 1.0, "Should parse 1000 complex paths in under 1 second")
        
        // Test that parsed nodes are properly comparable
        let uniqueNodes = Set(parsedNodes)
        XCTAssertEqual(uniqueNodes.count, 1000, "All nodes should be unique")
    }
}

// MARK: - Error Conformance

extension FileSystemNodeError: @retroactive Equatable {
    public static func == (lhs: FileSystemNodeError, rhs: FileSystemNodeError) -> Bool {
        switch (lhs, rhs) {
        case (.missingDelimiter, .missingDelimiter):
            return true
        case (.insufficientPathComponents, .insufficientPathComponents):
            return true
        case (.parsingError(let lStage, let lContent, let lPos), .parsingError(let rStage, let rContent, let rPos)):
            return lStage == rStage && lContent == rContent && lPos == rPos
        case (.securityViolation(let lReason), .securityViolation(let rReason)):
            return lReason == rReason
        case (.pathTooLong(let lMax, let lActual), .pathTooLong(let rMax, let rActual)):
            return lMax == rMax && lActual == rActual
        case (.invalidCharacters(let lChars), .invalidCharacters(let rChars)):
            return lChars == rChars
        case (.malformedBraces(let lReason), .malformedBraces(let rReason)):
            return lReason == rReason
        case (.unicodeSecurityViolation(let lReason), .unicodeSecurityViolation(let rReason)):
            return lReason == rReason
        default:
            return false
        }
    }
}