import Foundation
import PreviewSnapshotsCatalog
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

@main
enum PreviewCatalogCommand {
    static let usage = """
    Usage: preview-catalog DIRECTORY [--title TITLE]

    Generate index.html beside catalog.json and its PNG images.
    The resulting gallery opens directly from disk without a web server.
    """

    static func main() {
        var arguments = Array(CommandLine.arguments.dropFirst())
        var title = "Component catalog"
        var directories: [String] = []
        var positionalOnly = false
        while !arguments.isEmpty {
            let argument = arguments.removeFirst()
            if positionalOnly {
                directories.append(argument)
            } else {
                switch argument {
                case "-h", "--help":
                    print(usage)
                    return
                case "--title":
                    guard !arguments.isEmpty else { fail("--title requires a value.") }
                    title = arguments.removeFirst()
                case "--": positionalOnly = true
                default:
                    guard !argument.hasPrefix("-") else { fail("Unknown option: \(argument)") }
                    directories.append(argument)
                }
            }
        }
        guard directories.count == 1, let path = directories.first else { fail(usage) }
        do {
            let directory = URL(fileURLWithPath: path, isDirectory: true)
            let destination = try SnapshotCatalogHTMLGenerator.generate(in: directory, title: title)
            print("Generated gallery: \(destination.path)")
            print("Open in a browser: \(destination.absoluteString)")
        } catch {
            fail(error.localizedDescription)
        }
    }

    private static func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("error: \(message)\n".utf8))
        exit(EXIT_FAILURE)
    }
}
