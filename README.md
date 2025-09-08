# FileSystem Path Parser Project

A Swift project demonstrating robust filesystem path parsing with support for complex metadata structures commonly found in file management systems.

## 📦 FileSystemNode Package

**Core parsing library** that handles complex filesystem paths with alternative data streams and extended attributes.

### What It Parses

```swift
// Standard paths
"/Users/Documents/file.txt"

// Complex paths with streams and attributes
"/Users/report.pdf:backup|signed?{legal:true}|{date:2023-12-01}"
```

### Key Features

- **Smart Parsing**: Brace-aware parsing that correctly handles colons inside `{key:value}` pairs
- **Case-Insensitive**: All comparisons and equality operations ignore case differences
- **Security First**: Protection against path traversal, null byte injection, and Unicode attacks
- **Performance Optimized**: Cached operations for high-frequency parsing and comparison
- **Protocol Complete**: Equatable, Comparable, Hashable, Codable, CustomStringConvertible


### Error Handling

```swift
do {
    let node = try FileSystemNode.parse(input)
} catch FileSystemNodeError.missingDelimiter {
    // Handle missing leading '/'
} catch FileSystemNodeError.insufficientPathComponents {
    // Handle paths with < 2 components
} catch FileSystemNodeError.securityViolation(let reason) {
    // Handle security issues (path traversal, injection attacks)
} catch FileSystemNodeError.malformedBraces(let reason) {
    // Handle unbalanced braces in attributes
}
```

## Architecture Highlights

- **Security-First Design**: Input validation prevents path traversal, injection attacks
- **Performance Optimized**: Cached comparisons for high-frequency operations
- **Comprehensive Testing**: 23 test cases covering edge cases and security scenarios
- **Production-Ready**: Proper error handling and resource management
- **Clean Architecture**: Clear separation between parsing logic and business logic


### Basic Usage

```swift
import FileSystemNode

// Parse a complex path
let node = try FileSystemNode.parse("/Users/file.txt:backup?{encrypted:true}")

// Extract components
print(node.fileName)                    // "file.txt"
print(node.fileExtension)               // "txt"
print(node.alternativeDataStreams)      // ["backup"]
print(node.extendedAttributes)          // ["{encrypted:true}"]
print(node.plainPath())                 // "/Users/file.txt"

// Case-insensitive operations work automatically
let path1 = try FileSystemNode.parse("/Users/FILE.txt")
let path2 = try FileSystemNode.parse("/users/file.TXT")
print(path1 == path2)                   // true

// Use in collections
var uniquePaths = Set<FileSystemNode>()
uniquePaths.insert(path1)
uniquePaths.insert(path2)               // Only one entry due to case-insensitive equality
print(uniquePaths.count)                // 1
```

## 🚀 FileManagerExample Project

**Real-world demonstration** showing how to use FileSystemNode in a cloud storage synchronization system.

### What It Demonstrates

#### 1. Cloud File Management with Complex Paths
```swift
func processComplexPath(_ pathString: String) {
    do {
        let node = try FileSystemNode.parse(pathString)
        
        // Extract all components automatically
        print("📂 Path: \(node.plainPath())")
        print("📄 File: \(node.fileName ?? "unknown")")
        
        // Handle streams and attributes
        if !node.alternativeDataStreams.isEmpty {
            print("💾 Streams: \(node.alternativeDataStreams)")
        }
        if !node.extendedAttributes.isEmpty {
            print("⚙️  Attributes: \(node.extendedAttributes)")
        }
        
    } catch {
        print("❌ Failed to process \(pathString): \(error.localizedDescription)")
    }
}
```

#### 2. Batch Processing with Error Handling
```swift
static func batchProcess(_ paths: [String]) {
    var successful: [FileSystemNode] = []
    var failed: [(String, Error)] = []
    
    // Process all paths, collecting results
    for path in paths {
        do {
            let node = try FileSystemNode.parse(path)
            successful.append(node)
        } catch {
            failed.append((path, error))
        }
    }
    
    print("📊 Results: \(successful.count) successful, \(failed.count) failed")
}
```

### Running the Demo

```bash
cd FileManagerExample
swift run
```

The demo shows:
1. **Complex Path Processing** - Handling paths with streams and attributes
2. **Batch Processing** - Processing multiple files with comprehensive error handling

## Quick Start

```bash
# Build both packages
swift build

# Run the example demo
cd FileManagerExample && swift run

# Run comprehensive tests
cd FileSystemNodePackage && swift test
```

## Requirements

- Swift 5.7+
- macOS 10.15+

## Project Structure

```
FileManagerExample/
├── Package.swift                    # Swift package definition
├── Sources/FileManagerExample/
│   └── main.swift                  # Complete demo implementation
└── .build/                         # Build artifacts

FileSystemNodePackage/
├── Package.swift                   # Core library package definition
├── Sources/FileSystemNode/
│   └── FileSystemNode.swift       # Main parsing implementation
├── Tests/FileSystemNodeTests/
│   └── FileSystemNodeTests.swift  # Comprehensive test suite
└── .build/                        # Build artifacts
```
