internal import UIKit

/// A tappable view that does not steal drags from a parent `UIScrollView`.
final class KitPressableControl: UIView, UIContextMenuInteractionDelegate, UIGestureRecognizerDelegate {
  var onPress: (() -> Void)?
  var onLongPress: (() -> Void)? {
    didSet { syncLongPress() }
  }
  var menuProvider: (() -> UIMenu?)?
  var tapMenuProvider: (() -> UIMenu?)? {
    didSet { syncTapMenu() }
  }
  var disabled = false {
    didSet {
      alpha = disabled ? 0.35 : 1
      isUserInteractionEnabled = disabled == false
      tapMenuButton.isEnabled = disabled == false
    }
  }

  private var longFired = false
  private var longPress: UILongPressGestureRecognizer?
  private var contextInteraction: UIContextMenuInteraction?
  private lazy var tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
  private lazy var tapMenuButton: UIButton = {
    let button = UIButton(type: .custom)
    button.showsMenuAsPrimaryAction = true
    button.backgroundColor = .clear
    return button
  }()

  override init(frame: CGRect) {
    super.init(frame: frame)
    isAccessibilityElement = true
    tap.cancelsTouchesInView = false
    tap.delegate = self
    addGestureRecognizer(tap)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func setContextMenuEnabled(_ enabled: Bool) {
    if enabled {
      if contextInteraction == nil {
        let interaction = UIContextMenuInteraction(delegate: self)
        addInteraction(interaction)
        contextInteraction = interaction
      }
    } else if let contextInteraction {
      removeInteraction(contextInteraction)
      self.contextInteraction = nil
    }
  }

  func derivedAccessibilityLabel() -> String? {
    collectLabels(in: self).joined(separator: ", ").nilIfEmpty
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if tapMenuButton.superview === self {
      tapMenuButton.frame = bounds
      bringSubviewToFront(tapMenuButton)
    }
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesBegan(touches, with: event)
    guard disabled == false, tapMenuButton.superview == nil else { return }
    UIView.animate(withDuration: 0.12) { self.alpha = 0.6 }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesEnded(touches, with: event)
    restoreAlpha()
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    super.touchesCancelled(touches, with: event)
    restoreAlpha()
  }

  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
    other is UIPanGestureRecognizer
  }

  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
    var node = touch.view
    while let current = node, current !== self {
      if current is UIControl || current is KitPressableControl { return false }
      node = current.superview
    }
    return true
  }

  override func accessibilityActivate() -> Bool {
    guard disabled == false, let onPress else { return false }
    onPress()
    return true
  }

  @objc private func handleTap() {
    guard disabled == false else { return }
    if tapMenuProvider?() != nil {
      return
    }
    onPress?()
  }

  @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
    guard recognizer.state == .began else { return }
    onLongPress?()
  }

  func contextMenuInteraction(
    _ interaction: UIContextMenuInteraction,
    configurationForMenuAtLocation location: CGPoint
  ) -> UIContextMenuConfiguration? {
    guard let menu = menuProvider?() else { return nil }
    return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { _ in menu }
  }

  private func syncLongPress() {
    if onLongPress != nil {
      if longPress == nil {
        let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        recognizer.minimumPressDuration = 0.45
        recognizer.delegate = self
        addGestureRecognizer(recognizer)
        tap.require(toFail: recognizer)
        longPress = recognizer
      }
    }
    longPress?.isEnabled = onLongPress != nil
  }

  private func syncTapMenu() {
    if let menu = tapMenuProvider?() {
      tapMenuButton.menu = menu
      if tapMenuButton.superview !== self {
        addSubview(tapMenuButton)
      }
      tapMenuButton.frame = bounds
    } else {
      tapMenuButton.menu = nil
      tapMenuButton.removeFromSuperview()
    }
  }

  private func restoreAlpha() {
    UIView.animate(withDuration: 0.12) { self.alpha = self.disabled ? 0.35 : 1 }
  }

  private func collectLabels(in view: UIView) -> [String] {
    var labels: [String] = []
    if let label = view as? UILabel, let text = label.text, text.isEmpty == false {
      labels.append(text)
    }
    if let button = view as? UIButton, let text = button.title(for: .normal), text.isEmpty == false {
      labels.append(text)
    }
    if let field = view as? UITextField, let text = field.text, text.isEmpty == false {
      labels.append(text)
    }
    for child in view.subviews where child !== tapMenuButton {
      labels.append(contentsOf: collectLabels(in: child))
    }
    return labels
  }
}

private extension String {
  var nilIfEmpty: String? { isEmpty ? nil : self }
}
