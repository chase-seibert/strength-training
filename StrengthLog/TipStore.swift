import Observation
import StoreKit
import SwiftUI

enum TipLevel: String, CaseIterable, Identifiable {
  case small, medium, large

  var id: String { "com.cseibert.StrengthLog.tip.\(rawValue)" }

  var title: String {
    switch self {
    case .small: "Small tip"
    case .medium: "Medium tip"
    case .large: "Large tip"
    }
  }
}

@MainActor @Observable
final class TipStore {
  private(set) var products: [Product] = []
  private(set) var isLoading = false
  private(set) var purchasingID: String?
  private(set) var message: String?

  func loadProducts() async {
    guard !isLoading else { return }
    isLoading = true
    defer { isLoading = false }
    do {
      let available = try await Product.products(for: TipLevel.allCases.map(\.id))
      products = TipLevel.allCases.compactMap { level in
        available.first { $0.id == level.id }
      }
      if products.isEmpty {
        message = "Tips are currently unavailable. Please try again later."
      } else {
        message = nil
      }
    } catch {
      products = []
      message = "Couldn’t load tips. Check your connection and try again."
    }
  }

  func purchase(_ product: Product) async {
    guard purchasingID == nil, TipLevel.allCases.contains(where: { $0.id == product.id })
    else { return }
    purchasingID = product.id
    message = nil
    defer { purchasingID = nil }
    do {
      switch try await product.purchase() {
      case .success(let result):
        guard case .verified(let transaction) = result else {
          message = "The purchase couldn’t be verified. Please try again later."
          return
        }
        await transaction.finish()
        message = "Thank you for supporting Lift Chase!"
      case .pending:
        message = "Your tip is pending Apple’s approval."
      case .userCancelled:
        break
      @unknown default:
        message = "The purchase couldn’t be completed. Please try again later."
      }
    } catch {
      message = "The purchase couldn’t be completed. Please try again later."
    }
  }

  func observeTransactions() async {
    for await result in StoreKit.Transaction.updates {
      guard case .verified(let transaction) = result,
        TipLevel.allCases.contains(where: { $0.id == transaction.productID })
      else { continue }
      await transaction.finish()
      message = "Thank you for supporting Lift Chase!"
    }
  }
}

struct TipView: View {
  @Environment(TipStore.self) private var store

  var body: some View {
    List {
      Section {
        if store.isLoading {
          SwiftUI.ProgressView("Loading tips…")
        } else if store.products.isEmpty {
          Button("Try again") { Task { await store.loadProducts() } }
        } else {
          ForEach(store.products, id: \.id) { product in
            Button {
              Task { await store.purchase(product) }
            } label: {
              HStack {
                Text(TipLevel.allCases.first { $0.id == product.id }?.title ?? product.displayName)
                Spacer()
                if store.purchasingID == product.id {
                  SwiftUI.ProgressView()
                } else {
                  Text(product.displayPrice).foregroundStyle(Theme.coachSecondary)
                }
              }
            }
            .disabled(store.purchasingID != nil)
            .accessibilityIdentifier("tip-\(product.id)")
          }
        }
        if let message = store.message {
          Text(message).font(.footnote).foregroundStyle(Theme.coachSecondary)
        }
      } footer: {
        Text("Tips are optional one-time purchases. All Lift Chase features remain free.")
      }
      .listRowBackground(Theme.coachCard)
    }
    .scrollContentBackground(.hidden)
    .background(Theme.coachBackground.ignoresSafeArea())
    .navigationTitle("Leave a tip")
    .task { await store.loadProducts() }
  }
}
