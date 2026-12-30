internal import UIKit

/// Calls `onAttach` when the host view enters a window.
final class KitAttachHook: UIView {
  var onAttach: (() -> Void)?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isHidden = true
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil {
      onAttach?()
    }
  }
}
