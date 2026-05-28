import Foundation
import SebCore

let cli = SebCLI()
let exitCode = cli.run(arguments: Array(CommandLine.arguments.dropFirst()))

if exitCode != 0 {
    exit(Int32(exitCode))
}
