internal import UIKit

enum KitHaptics {
  static func play(_ kind: HapticKind) {
    switch kind {
    case .light:
      UIImpactFeedbackGenerator(style: .light).impactOccurred()
    case .medium:
      UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    case .heavy:
      UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
    case .soft:
      UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    case .rigid:
      UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    case .success:
      UINotificationFeedbackGenerator().notificationOccurred(.success)
    case .warning:
      UINotificationFeedbackGenerator().notificationOccurred(.warning)
    case .error:
      UINotificationFeedbackGenerator().notificationOccurred(.error)
    case .selection:
      UISelectionFeedbackGenerator().selectionChanged()
    }
  }
}
