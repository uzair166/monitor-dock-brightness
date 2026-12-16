import BrightnessKit
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
let runner = CLIRunner(catalog: SystemDisplayCatalog(), version: BuildInfo.version) { print($0) }
exit(runner.run(Array(CommandLine.arguments.dropFirst())).rawValue)
