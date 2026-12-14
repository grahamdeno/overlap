import Foundation
import Observation
import StoreKit

/// Overlap Pro: one purchase, kept by Apple. Nothing about it is stored or sent by Overlap itself.
@MainActor
@Observable
final class Purchases {
    private(set) var isPro: Bool
    private(set) var product: Product?
    private(set) var busy = false
    /// A short line to show after a purchase or restore didn't go through.
    var message: String?
    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        // Demo mode (screenshots) shows Pro, except for the screenshot of the Pro sheet itself.
        isPro = (AppModel.isDemo && AppModel.demoShot != "pro") || UserDefaults.standard.bool(forKey: SettingsKey.proCached)
        guard !AppModel.isDemo else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let t) = result { await t.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await loadProduct()
        }
    }

    /// "$4.99", or nil until the App Store answers.
    var price: String? { product?.displayPrice }

    func loadProduct() async {
        product = try? await Product.products(for: [ProRules.productID]).first
    }

    func refresh() async {
        guard !AppModel.isDemo else { return }
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, t.productID == ProRules.productID, t.revocationDate == nil { owned = true }
        }
        setPro(owned)
    }

    func buy() async {
        if product == nil { await loadProduct() }
        guard let product else {
            message = "The App Store isn't answering. Try again in a moment."
            return
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let t) = verification {
                    await t.finish()
                    setPro(true)
                } else {
                    message = "The purchase couldn't be confirmed. Try Restore purchase."
                }
            case .pending:
                message = "Waiting for approval. Pro turns on as soon as it's approved."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "The purchase didn't go through. Try again."
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
        } catch {
            message = "Couldn't reach the App Store. Try again."
            return
        }
        await refresh()
        message = isPro ? nil : "No Overlap Pro purchase found for this Apple Account."
    }

    private func setPro(_ on: Bool) {
        isPro = on
        UserDefaults.standard.set(on, forKey: SettingsKey.proCached)
        NotificationCenter.default.post(name: .overlapProChanged, object: nil)
    }
}

extension Notification.Name {
    static let overlapProChanged = Notification.Name("overlapProChanged")
}
