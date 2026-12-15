import Foundation

enum AppServices {
    static let library = PhotoLibraryService()
    static let queue = CompressionQueueActor(library: library)
    static let duplicates = DuplicateDetector(library: library)
}
