import Foundation
import FileSystemNode

// MARK: - Real-World Example: Cloud Storage Synchronization System

/// Represents a file in a cloud storage system with metadata
struct CloudFile {
    let node: FileSystemNode
    let size: Int64
    let modifiedDate: Date
    let checksum: String
    let isEncrypted: Bool
    
    init(path: String, size: Int64, modifiedDate: Date, checksum: String, isEncrypted: Bool = false) throws {
        self.node = try FileSystemNode.parse(path)
        self.size = size
        self.modifiedDate = modifiedDate
        self.checksum = checksum
        self.isEncrypted = isEncrypted
    }
    
    /// Returns a path with backup stream if this file has backup metadata
    func withBackupStream(_ backupId: String) -> String {
        return node.plainPath() + ":backup_\(backupId)"
    }
    
    /// Returns a path with encryption metadata
    func withEncryptionMetadata(_ keyId: String) -> String {
        return node.plainPath() + "?{encrypted:true}|{keyId:\(keyId)}"
    }
}

/// A cloud storage synchronization manager
class CloudSyncManager {
    private var files: [String: CloudFile] = [:]
    private var conflictResolutions: Set<FileSystemNode> = []
    
    /// Add a file to the sync manager
    func addFile(_ file: CloudFile) {
        let key = file.node.plainPath()
        files[key] = file
        print("📁 Added: \(file.node.description)")
    }
    
    /// Process a complex file path with streams and attributes
    func processComplexPath(_ pathString: String) {
        do {
            let node = try FileSystemNode.parse(pathString)
            
            print("\n🔍 Processing: \(pathString)")
            print("   📂 Path: \(node.plainPath())")
            print("   📄 File: \(node.fileName ?? "unknown")")
            print("   🏷️  Extension: \(node.fileExtension ?? "none")")
            
            if !node.alternativeDataStreams.isEmpty {
                print("   💾 Data Streams:")
                for stream in node.alternativeDataStreams {
                    print("      - \(stream)")
                }
            }
            
            if !node.extendedAttributes.isEmpty {
                print("   ⚙️  Attributes:")
                for attr in node.extendedAttributes {
                    print("      - \(attr)")
                }
            }
            
            // Simulate conflict resolution
            if node.alternativeDataStreams.contains(where: { $0.contains("conflict") }) {
                conflictResolutions.insert(node)
                print("   ⚠️  Conflict detected - added to resolution queue")
            }
            
        } catch {
            print("❌ Failed to process \(pathString): \(error.localizedDescription)")
        }
    }
    
    
    /// Show conflict resolution status
    func showConflictStatus() {
        print("\n⚠️  Conflict Resolution Queue (\(conflictResolutions.count) items):")
        for node in conflictResolutions.sorted() {
            print("   - \(node.description)")
        }
    }
}

/// Demonstrates advanced FileSystemNode usage
class AdvancedFileOperations {
    
    /// Batch process multiple file paths
    static func batchProcess(_ paths: [String]) {
        print("\n📊 Batch Processing \(paths.count) paths:")
        
        var successful: [FileSystemNode] = []
        var failed: [(String, Error)] = []
        
        for path in paths {
            do {
                let node = try FileSystemNode.parse(path)
                successful.append(node)
            } catch {
                failed.append((path, error))
            }
        }
        
        print("   ✅ Successful: \(successful.count)")
        print("   ❌ Failed: \(failed.count)")
        
        // Group by file type
        let groupedByExtension = Dictionary(grouping: successful) { node in
            node.fileExtension ?? "no_extension"
        }
        
        print("\n📋 Files by extension:")
        for (ext, nodes) in groupedByExtension.sorted(by: { $0.key < $1.key }) {
            print("   .\(ext): \(nodes.count) files")
        }
    }
    
}

// MARK: - Demo Execution

func main() {
    print("🚀 FileSystemNode Real-World Example")
    print("=====================================\n")
    
    let syncManager = CloudSyncManager()
    
    // Create some sample files
    do {
        let files = [
            try CloudFile(
                path: "/Users/Documents/presentation.pptx",
                size: 2_048_576,
                modifiedDate: Date(),
                checksum: "abc123"
            ),
            try CloudFile(
                path: "/Users/Downloads/vacation_photos.zip",
                size: 50_000_000,
                modifiedDate: Date().addingTimeInterval(-3600),
                checksum: "def456"
            ),
            try CloudFile(
                path: "/Users/Projects/mobile_app/main.swift",
                size: 15_234,
                modifiedDate: Date().addingTimeInterval(-7200),
                checksum: "ghi789"
            )
        ]
        
        for file in files {
            syncManager.addFile(file)
        }
        
    } catch {
        print("Error creating sample files: \(error)")
        return
    }
    
    // Process complex paths with streams and attributes
    let complexPaths = [
        "/Users/Documents/contract.pdf:signed|notarized?{legal:true}|{date:2023-12-01}",
        "no_leading_slash.txt" // This will fail - no leading slash
    ]
    
    for path in complexPaths {
        syncManager.processComplexPath(path)
    }
    
    // Show conflict status
    syncManager.showConflictStatus()
    
    // Batch processing demonstration
    let batchPaths = [
        "/Users/file1.txt",
        "/Users/file2.pdf",
        "invalid_path.txt", // Will fail
        "/single_component.txt" // Will fail
    ]
    
    AdvancedFileOperations.batchProcess(batchPaths)
    
    print("\n✨ Demo completed successfully!")
}

// MARK: - Main execution

// Run the demo
main()