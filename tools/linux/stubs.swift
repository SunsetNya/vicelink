import Foundation
// Minimal stand-ins to run the core outside a Mac.
struct CLLocationCoordinate2D { var latitude: Double; var longitude: Double }
final class NLEmbedding: @unchecked Sendable { enum L { case english, spanish }; static func sentenceEmbedding(for l: L) -> NLEmbedding? { nil }; func vector(for t: String) -> [Double]? { nil } }
struct CGImage: Sendable {}
