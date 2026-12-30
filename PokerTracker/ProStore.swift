import Foundation
import StoreKit

/// Abonnement Focus Zone Pro (StoreKit 2). Tant qu'Apple ne renvoie aucun produit, rien n'est verrouillé.
@MainActor
final class ProStore {
    static let shared = ProStore()
    private let ids = ["monthly", "quarterly", "yearly", "lifetime"].map { "com.jetaime.pokertracker.pro.\($0)" }
    private var products: [Product] = []
    private var listener: Task<Void, Never>?

    private init() {
        listener = Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
            }
        }
    }

    private func isPro() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, ids.contains(t.productID), t.revocationDate == nil { return true }
        }
        return false
    }

    func status() async -> [String: Any] {
        if products.isEmpty { products = (try? await Product.products(for: ids)) ?? [] }
        var list: [[String: Any]] = []
        for p in products {
            var trial = false
            if let sub = p.subscription, sub.introductoryOffer?.paymentMode == .freeTrial {
                trial = await sub.isEligibleForIntroOffer
            }
            list.append(["id": p.id, "price": p.displayPrice, "trial": trial])
        }
        let pro = await isPro()
        return ["available": !products.isEmpty, "pro": pro, "products": list]
    }

    func buy(_ id: String) async {
        guard let product = products.first(where: { $0.id == id }),
              let result = try? await product.purchase() else { return }
        if case .success(let verification) = result, case .verified(let t) = verification { await t.finish() }
    }

    func restore() async { try? await AppStore.sync() }
}
