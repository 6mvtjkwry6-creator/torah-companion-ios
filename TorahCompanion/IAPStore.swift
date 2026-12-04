import Foundation
import StoreKit

/// Apple In-App Purchase (StoreKit 2) for Torah Companion Pro.
/// The website asks for products / purchase / restore / sync through the bridge in ShellView.
/// Signed transactions are returned to the page, which sends them to the server for verification.
final class IAPStore {
    static let ids = ["torah.pro.monthly", "torah.pro.yearly"]

    // MARK: Products

    func products() async -> [String: Any] {
        do {
            let items = try await Product.products(for: Self.ids)
            let sorted = items.sorted { $0.price < $1.price }
            var rows: [[String: Any]] = []
            for p in sorted {
                var row: [String: Any] = [
                    "id": p.id,
                    "title": p.id.hasSuffix("yearly") ? "Yearly" : "Monthly",
                    "price": p.displayPrice,
                    "period": periodText(p)
                ]
                if let sub = p.subscription,
                   let offer = sub.introductoryOffer,
                   offer.paymentMode == .freeTrial,
                   await sub.isEligibleForIntroOffer {
                    row["trial"] = trialText(offer.period)
                }
                rows.append(row)
            }
            return ["products": rows]
        } catch {
            return ["error": "load_failed"]
        }
    }

    private func periodText(_ p: Product) -> String {
        switch p.subscription?.subscriptionPeriod.unit {
        case .year: return "per year"
        case .month: return "per month"
        case .week: return "per week"
        default: return ""
        }
    }

    private func trialText(_ period: Product.SubscriptionPeriod) -> String {
        let unit: String
        switch period.unit {
        case .day: unit = "day"
        case .week: unit = "week"
        case .month: unit = "month"
        case .year: unit = "year"
        @unknown default: unit = "day"
        }
        return "\(period.value)-\(unit) free trial"
    }

    // MARK: Purchase

    func purchase(_ id: String) async -> [String: Any] {
        guard Self.ids.contains(id),
              let product = try? await Product.products(for: [id]).first else {
            return ["status": "error"]
        }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    return ["status": "success", "jws": verification.jwsRepresentation]
                case .unverified:
                    return ["status": "error"]
                }
            case .pending:
                return ["status": "pending"]
            case .userCancelled:
                return ["status": "cancelled"]
            @unknown default:
                return ["status": "error"]
            }
        } catch {
            return ["status": "error"]
        }
    }

    // MARK: Restore / sync

    func restore() async -> [String: Any] {
        try? await AppStore.sync()
        return await entitlements()
    }

    func entitlements() async -> [String: Any] {
        var list: [String] = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, Self.ids.contains(transaction.productID) {
                list.append(result.jwsRepresentation)
            }
        }
        return ["jws": list]
    }
}
