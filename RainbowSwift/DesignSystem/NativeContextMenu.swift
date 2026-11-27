// Port of src/components/native-context-menu/contextMenu.ios.tsx:38-65
import SwiftUI
import UIKit

struct NativeContextMenu<Content: View>: UIViewControllerRepresentable {
  let title: String
  let actions: () -> [UIMenuElement]
  let primaryAction: Bool
  let content: Content

  init(title: String, primaryAction: Bool = false, actions: @escaping () -> [UIMenuElement], @ViewBuilder content: () -> Content) {
    self.title = title
    self.primaryAction = primaryAction
    self.actions = actions
    self.content = content()
  }

  func makeCoordinator() -> Coordinator { Coordinator(title: title, actions: actions) }

  func makeUIViewController(context: Context) -> UIHostingController<Content> {
    let controller = UIHostingController(rootView: content)
    controller.view.backgroundColor = .clear
    if primaryAction {
      let button = UIButton(type: .system)
      button.frame = controller.view.bounds
      button.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      button.showsMenuAsPrimaryAction = true
      button.accessibilityLabel = title
      button.menu = UIMenu(title: title, children: actions())
      controller.view.addSubview(button)
      context.coordinator.button = button
    } else {
      controller.view.addInteraction(UIContextMenuInteraction(delegate: context.coordinator))
    }
    return controller
  }

  func updateUIViewController(_ controller: UIHostingController<Content>, context: Context) {
    controller.rootView = content
    context.coordinator.title = title
    context.coordinator.actions = actions
    context.coordinator.button?.accessibilityLabel = title
    context.coordinator.button?.menu = UIMenu(title: title, children: actions())
  }

  func sizeThatFits(_ proposal: ProposedViewSize, uiViewController: UIHostingController<Content>, context: Context) -> CGSize? {
    uiViewController.sizeThatFits(in: CGSize(width: proposal.width ?? UIView.layoutFittingExpandedSize.width,
                                            height: proposal.height ?? UIView.layoutFittingExpandedSize.height))
  }

  final class Coordinator: NSObject, UIContextMenuInteractionDelegate {
    var title: String
    var actions: () -> [UIMenuElement]
    weak var button: UIButton?

    init(title: String, actions: @escaping () -> [UIMenuElement]) {
      self.title = title
      self.actions = actions
    }

    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
      UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
        guard let self else { return nil }
        return UIMenu(title: self.title, children: self.actions())
      }
    }
  }
}
