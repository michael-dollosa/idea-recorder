import FoundationModels
import SwiftUI

/// The kind of idea. Apple Intelligence picks one; the person can change it.
@Generable
enum IdeaCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case product
    case business
    case creative
    case work
    case personal
    case learning
    case other

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .product: "Product"
        case .business: "Business"
        case .creative: "Creative"
        case .work: "Work"
        case .personal: "Personal"
        case .learning: "Learning"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .product: "shippingbox"
        case .business: "chart.line.uptrend.xyaxis"
        case .creative: "paintpalette"
        case .work: "briefcase"
        case .personal: "person"
        case .learning: "book"
        case .other: "lightbulb"
        }
    }
}
