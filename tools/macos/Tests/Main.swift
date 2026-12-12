import Foundation

@main
struct RunTests {
    static func main() throws {
        let args = CommandLine.arguments
        if args.dropFirst() == ["--probe"] {
            do {
                try MacHID.connected { link in
                    let version = try Bootloader(channel: link).check()
                    print("LM-EA9 CHECK returned \(version). No update requested.")
                }
            } catch {
                print(error.localizedDescription)
                exit(2)
            }
            return
        }
        let resources = URL(fileURLWithPath: args[1])
        let output = URL(fileURLWithPath: args[2])
        try testLensReview(resources)
        try testUSB(resources, output)
        try testPhotos(output)
    }
}
