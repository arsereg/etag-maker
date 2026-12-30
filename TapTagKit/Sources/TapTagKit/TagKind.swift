import Foundation

public enum TagKind: Equatable, Sendable {
    case rev22
    /// Waveshare boards made before Rev2.2, which use another chip and protocol.
    case originalWaveshare
    case unknown

    /// Identifies an ISO 7816 tag by the historical bytes it announces.
    public static func iso7816(historicalBytes: Data?) -> TagKind {
        historicalBytes?.starts(with: Data("YZRCOS".utf8)) == true ? .rev22 : .unknown
    }

    /// Identifies a MIFARE-type tag by its identifier.
    public static func miFare(identifier: Data) -> TagKind {
        identifier == Data("WSDZ10m".utf8) ? .originalWaveshare : .unknown
    }

    public var name: String {
        switch self {
        case .rev22: "Waveshare Rev2.2"
        case .originalWaveshare: "Waveshare original"
        case .unknown: "Unknown"
        }
    }
}
