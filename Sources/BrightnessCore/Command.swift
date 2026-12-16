public enum Adjustment: Equatable, Sendable {
    case absolute(Int)
    case relative(Int)
}

public enum UsageError: Error, Equatable, Sendable {
    case missingFeature, missingValue, missingDisplay
    case unknownFeature(String), invalidValue(String), unknownCommand(String), unknownOption(String)
}

/// The command-line interface, parsed purely so every form is tested without running anything.
public enum Command: Equatable, Sendable {
    case list, doctor, version, help
    case get(VCPCode, display: String?, raw: Bool)
    case set(VCPCode, Adjustment, display: String?, raw: Bool)

    public static let featureNames: [(name: String, code: VCPCode)] = [
        ("brightness", .brightness), ("contrast", .contrast), ("volume", .volume), ("mute", .mute), ("input", .input),
    ]

    public static func parse(_ arguments: [String]) -> Result<Command, UsageError> {
        var words: [String] = []
        var display: String?
        var raw = false
        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--display", "-d":
                index += 1
                guard index < arguments.count else { return .failure(.missingDisplay) }
                display = arguments[index]
            case "--raw":
                raw = true
            case "--version", "-v":
                return .success(.version)
            case "--help", "-h":
                return .success(.help)
            case _ where argument.hasPrefix("--"):
                return .failure(.unknownOption(argument))
            default:
                words.append(argument)
            }
            index += 1
        }
        switch words.first {
        case nil, "list": return .success(.list)
        case "doctor": return .success(.doctor)
        case "help": return .success(.help)
        case "get":
            return feature(words.dropFirst().first).map { .get($0, display: display, raw: raw) }
        case "set":
            return feature(words.dropFirst().first).flatMap { code in
                adjustment(words.dropFirst(2).first).map { .set(code, $0, display: display, raw: raw) }
            }
        case let other?:
            return .failure(.unknownCommand(other))
        }
    }

    private static func feature(_ word: String?) -> Result<VCPCode, UsageError> {
        guard let word else { return .failure(.missingFeature) }
        if let named = featureNames.first(where: { $0.name == word.lowercased() }) { return .success(named.code) }
        let hex = word.lowercased().hasPrefix("0x") ? String(word.dropFirst(2)) : nil
        if let hex, let code = UInt8(hex, radix: 16) { return .success(VCPCode(code)) }
        return .failure(.unknownFeature(word))
    }

    private static func adjustment(_ word: String?) -> Result<Adjustment, UsageError> {
        guard let word else { return .failure(.missingValue) }
        guard let number = Int(word), abs(number) <= Int(UInt16.max) else { return .failure(.invalidValue(word)) }
        return .success(word.hasPrefix("+") || word.hasPrefix("-") ? .relative(number) : .absolute(number))
    }
}

/// Maps between percentages people think in and a feature's own range (often 0–100, sometimes 0–50).
public struct VCPScale: Sendable {
    public let maximum: UInt16

    public init(maximum: UInt16) { self.maximum = maximum }

    public func raw(fromPercent percent: UInt16) -> UInt16 {
        let bounded = UInt32(min(percent, 100))
        return UInt16((bounded * UInt32(maximum) + 50) / 100)
    }

    public func percent(fromRaw raw: UInt16) -> UInt16 {
        guard maximum > 0 else { return 0 }
        return UInt16((UInt32(min(raw, maximum)) * 100 + UInt32(maximum) / 2) / UInt32(maximum))
    }

    public func clamp(raw: Int) -> UInt16 { UInt16(max(0, min(raw, Int(maximum)))) }

    /// A slider position (0–100, fractional) to the nearest unit of this range.
    public func raw(fromSlider percent: Double) -> UInt16 {
        guard percent.isFinite else { return 0 }
        return clamp(raw: Int((min(max(percent, 0), 100) / 100 * Double(maximum)).rounded()))
    }

    public func raw(_ raw: UInt16, steppedBy percentPoints: Int) -> UInt16 {
        self.raw(raw, steppedBy: Double(percentPoints))
    }

    /// Moves `raw` by `percentPoints` of the range, as a whole number of units (at least one), so a step up
    /// followed by the same step down returns exactly to where it started.
    public func raw(_ raw: UInt16, steppedBy percentPoints: Double) -> UInt16 {
        guard percentPoints != 0, percentPoints.isFinite else { return raw }
        let units = max(1, Int((abs(percentPoints) * Double(maximum) / 100).rounded()))
        return clamp(raw: Int(raw) + (percentPoints > 0 ? units : -units))
    }
}
