import Foundation
import StoreKit
import TradeMemoryCore

/// Subscriptions through StoreKit 2. The free plan always keeps every safety and trust feature.
@MainActor
@Observable
final class PlanStore {
    private(set) var plan: Plan = .free
    private(set) var products: [Product] = []
    private(set) var purchaseFailed = false

    func observeTransactions() async {
        await refresh()
        for await update in Transaction.updates {
            if case .verified(let transaction) = update { await transaction.finish() }
            await refresh()
        }
    }

    func loadProducts() async {
        let ids = Plan.allCases.flatMap(\.productIDs)
        products = ((try? await Product.products(for: ids)) ?? []).sorted { $0.price < $1.price }
    }

    func buy(_ product: Product) async {
        purchaseFailed = false
        do {
            guard case .success(let result) = try await product.purchase() else { return }
            guard case .verified(let transaction) = result else {
                purchaseFailed = true
                return
            }
            await transaction.finish()
            await refresh()
        } catch {
            purchaseFailed = true
        }
    }

    func restore() async {
        do { try await AppStore.sync() } catch { purchaseFailed = true }
        await refresh()
    }

    private func refresh() async {
        var owned: Set<Plan> = []
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.revocationDate == nil,
               let plan = Plan.plan(forProductID: transaction.productID) {
                owned.insert(plan)
            }
        }
        plan = owned.contains(.smallTeam) ? .smallTeam : owned.contains(.professional) ? .professional : .free
    }
}
