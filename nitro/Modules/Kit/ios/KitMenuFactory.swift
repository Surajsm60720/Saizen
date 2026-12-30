internal import UIKit

enum KitMenuFactory {
  static func menu(items: [MenuItem], onSelect: @escaping (String) -> Void) -> UIMenu {
    let actions = items.map { item in
      var attributes: UIMenuElement.Attributes = []
      if item.destructive == true { attributes.insert(.destructive) }
      if item.disabled == true { attributes.insert(.disabled) }
      let image = item.symbol.flatMap { UIImage(systemName: $0) }
      return UIAction(
        title: item.title,
        image: image,
        attributes: attributes,
        state: item.checked == true ? .on : .off
      ) { _ in
        onSelect(item.id)
      }
    }
    return UIMenu(children: actions)
  }
}
