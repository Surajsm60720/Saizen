internal import UIKit

final class KitToastView: UIVisualEffectView {
  private let label = UILabel()

  init() {
    if #available(iOS 26.0, *) {
      super.init(effect: UIGlassEffect())
    } else {
      super.init(effect: UIBlurEffect(style: .systemChromeMaterialDark))
    }
    clipsToBounds = true
    layer.cornerRadius = 24
    layer.cornerCurve = .continuous
    label.font = UIFont.systemFont(ofSize: 15, weight: .medium)
    label.textColor = .white
    label.textAlignment = .center
    label.numberOfLines = 0
    contentView.addSubview(label)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func setMessage(_ message: String) {
    label.text = message
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    label.frame = contentView.bounds.insetBy(dx: 18, dy: 11)
  }

  override func sizeThatFits(_ size: CGSize) -> CGSize {
    let text = label.sizeThatFits(CGSize(width: min(340, size.width) - 36, height: size.height))
    return CGSize(width: min(340, text.width + 36), height: text.height + 22)
  }
}
