// Port of src/components/expanded-state/profile/ProfileModal.tsx
// ProfileModalContainer.js:12-22, KeyboardFixedOpenLayout.tsx:23-39:
// centered panel, screen width - 110, bottom padding 10 and optional iOS padding 80.
// ProfileModal.tsx:20-60,98-159: 24/19pt content inset, 30pt bottom inset,
// 6/5pt address margins, 2pt dividers and 58pt action rows.
// AvatarCircle.js:87-102: 60pt avatar with 2pt top and 12pt bottom margins.
// ProfileNameInput.js:10-22, styles/fonts.js:10-16,37-50: 23pt heavy name.
// useImportingWallet.ts:98-110: import profile enables additional keyboard padding.
import SwiftUI
import UIKit

struct WalletProfileModal: View {
  let address: String
  let initialName: String
  var onSubmit: (String) -> Void
  var onCancel: () -> Void
  var submitTitle: String
  var onAvatarChange: (String, Int) -> Void
  var placeholder: String
  var showsAvatar: Bool
  @State private var avatarURL: URL?
  @State private var emoji: String
  @State private var colorIndex: Int
  @State private var showAvatarBuilder = false
  var additionalKeyboardPadding = false

  @State private var name: String
  @State private var nameFocused = false
  @State private var keyboard = KeyboardFrameTracker.shared

  init(address: String, initialName: String, submitTitle: String = L.t("wallet.new.import_wallet"), placeholder: String = L.t("wallet.new.name_wallet"), showsAvatar: Bool = true, initialEmoji: String? = nil, initialColorIndex: Int? = nil, initialAvatarURL: URL? = nil, additionalKeyboardPadding: Bool = false, onAvatarChange: @escaping (String, Int) -> Void = { _, _ in }, onSubmit: @escaping (String) -> Void, onCancel: @escaping () -> Void) {
    self.address = address
    self.initialName = initialName
    self.submitTitle = submitTitle
    self.placeholder = placeholder
    self.showsAvatar = showsAvatar
    self.additionalKeyboardPadding = additionalKeyboardPadding
    self.onSubmit = onSubmit
    self.onAvatarChange = onAvatarChange
    _avatarURL = State(initialValue: initialAvatarURL)
    _emoji = State(initialValue: initialEmoji ?? AccountProfile.addressHashedEmoji(address))
    _colorIndex = State(initialValue: initialColorIndex ?? AccountProfile.addressHashedColorIndex(address))
    self.onCancel = onCancel
    _name = State(initialValue: initialName)
  }

  var body: some View {
    GeometryReader { geometry in
      // KeyboardFixedOpenLayout.tsx:26-30 avoids only the keyboard overlap with the shortened box.
      let boxHeight = geometry.size.height - (additionalKeyboardPadding ? 80 : 0)
      let avoidingHeight = min(boxHeight, keyboard.top)
      let safeTop = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.top ?? geometry.safeAreaInsets.top
      ZStack(alignment: .top) {
        RColor.shellBlackAlpha0_7.onTapGesture(perform: onCancel)
        VStack(spacing: 0) {
          VStack(spacing: 0) {
            if showsAvatar {
            Button { nameFocused = false; showAvatarBuilder = true } label: {
              if let avatarURL {
                AccountAvatarImage(url: avatarURL) { RColor.fillSecondary }
                .frame(width: 60, height: 60)
                .clipShape(Circle())
              } else {
                Text(emoji)
                  .font(.system(size: 38))
                  .frame(width: 60, height: 60)
                  .background(RColor.avatarPalette[colorIndex], in: Circle())
              }
            }
            .buttonStyle(.pressAnimation())
            .accessibilityLabel("Edit avatar")
            .padding(.top, 2).padding(.bottom, 12)
            } else {
              Color.clear.frame(height: 19)
            }
            ZStack {
              if name.isEmpty {
                Text(placeholder)
                  .font(.custom(RainbowWeight.heavy.rawValue, size: 23))
                  .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.3))
                  .allowsHitTesting(false)
                  .accessibilityHidden(true)
              }
              ProfileNameField(name: $name, focused: $nameFocused, placeholder: placeholder, tint: RColor.avatarPalette[colorIndex]) {
                onSubmit(name)
              }
            }.frame(height: 28)
            if !address.isEmpty {
            // ProfileModal.tsx:134-141 and copy-tooltip/CopyTooltip.ios.js:12-17 show an edit tooltip on tap.
            Text(AccountProfile.abbreviateAddress(address, truncationLength: 4, firstSectionLength: 4))
              .font(.custom(RainbowWeight.bold.rawValue, size: 18))
              .tracking(0.6)
              .foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.6))
              .padding(.top, 6).padding(.bottom, 5)
              .accessibilityHidden(true)
              .overlay {
                ProfileAddressCopyTooltip(address: address, onShow: { nameFocused = false }, onHide: { nameFocused = true })
              }
            }
          }
          .padding(.top, 24).padding(.horizontal, 19).padding(.bottom, 30)
          RColor.Legacy.rowDividerLight.frame(height: 2).padding(.horizontal, 19)
          Button { onSubmit(name) } label: {
            Text(submitTitle).font(.custom(RainbowWeight.semibold.rawValue, size: 20))
              .tracking(0.6).foregroundStyle(RColor.Legacy.appleBlue)
              .offset(y: -2)
              .frame(maxWidth: .infinity).frame(height: 58)
          }.buttonStyle(.pressAnimation())
          RColor.Legacy.rowDividerLight.frame(height: 2).padding(.horizontal, 19)
          Button(action: onCancel) {
            Text(L.t("button.cancel")).font(.custom(RainbowWeight.medium.rawValue, size: 20))
              .tracking(0.5).foregroundStyle(RColor.Legacy.blueGreyDark.opacity(0.6))
              .offset(y: -2)
              .frame(maxWidth: .infinity).frame(height: 58)
          }.buttonStyle(.pressAnimation())
        }
        .frame(maxWidth: max(0, geometry.size.width - 110))
        .background(RColor.surfacePrimary, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .rainbowShadow(RShadow.s18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, safeTop)
        .padding(.bottom, 10)
        .frame(height: max(0, avoidingHeight))
        if showAvatarBuilder {
          AvatarBuilder(emoji: $emoji, colorIndex: $colorIndex, onChange: { emoji, color in
            avatarURL = nil
            onAvatarChange(emoji, color)
          }) {
            showAvatarBuilder = false
            nameFocused = true
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .padding(.top, geometry.safeAreaInsets.top)
          .padding(.bottom, geometry.safeAreaInsets.bottom)
        }
      }
    }
    .ignoresSafeArea()
    .onAppear { nameFocused = true }
  }
}

// copy-tooltip/CopyTooltip.ios.js:6-17 presents a single copy action and restores focus on hide.
private struct ProfileAddressCopyTooltip: UIViewRepresentable {
  let address: String
  let onShow: () -> Void
  let onHide: () -> Void

  func makeUIView(context: Context) -> TooltipView { TooltipView() }

  func updateUIView(_ view: TooltipView, context: Context) {
    view.address = address
    view.onShow = onShow
    view.onHide = onHide
    view.accessibilityLabel = L.t("wallet.settings.copy_address_capitalized")
  }

  final class TooltipView: UIView, UIEditMenuInteractionDelegate {
    var address = ""
    var onShow: () -> Void = {}
    var onHide: () -> Void = {}
    private lazy var editMenu = UIEditMenuInteraction(delegate: self)

    override init(frame: CGRect) {
      super.init(frame: frame)
      isAccessibilityElement = true
      accessibilityTraits = .button
      addInteraction(editMenu)
      addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(showMenu)))
    }

    required init?(coder: NSCoder) { nil }

    @objc private func showMenu() {
      onShow()
      editMenu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: CGPoint(x: bounds.midX, y: bounds.midY)))
    }

    override func accessibilityActivate() -> Bool {
      showMenu()
      return true
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]) -> UIMenu? {
      UIMenu(children: [UIAction(title: L.t("wallet.settings.copy_address_capitalized")) { [weak self] _ in
        guard let self else { return }
        UIPasteboard.general.string = self.address
      }])
    }

    func editMenuInteraction(_ interaction: UIEditMenuInteraction, willDismissMenuFor configuration: UIEditMenuConfiguration, animator: any UIEditMenuInteractionAnimating) {
      animator.addCompletion { [weak self] in self?.onHide() }
    }
  }
}

private struct ProfileNameField: UIViewRepresentable {
  @Binding var name: String
  @Binding var focused: Bool
  let placeholder: String
  let tint: Color
  let onSubmit: () -> Void

  func makeCoordinator() -> Coordinator { Coordinator(self) }

  func makeUIView(context: Context) -> UITextField {
    let field = UITextField()
    field.delegate = context.coordinator
    field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
    field.font = UIFont(name: RainbowWeight.heavy.rawValue, size: 23)
    field.textAlignment = .center
    field.autocapitalizationType = .words
    field.autocorrectionType = .no
    field.spellCheckingType = .no
    // Input.tsx:29 textContentType 'none' → RCTBaseTextInputView.mm:275,345-347 sets "" (disables QuickType suggestions).
    field.textContentType = UITextContentType(rawValue: "")
    field.returnKeyType = .done
    return field
  }

  func updateUIView(_ field: UITextField, context: Context) {
    context.coordinator.parent = self
    if field.text != name { field.text = name }
    field.accessibilityLabel = placeholder
    field.textColor = UIColor(RColor.Legacy.dark)
    field.tintColor = UIColor(tint)
    if focused && !field.isFirstResponder { field.becomeFirstResponder() }
    if !focused && field.isFirstResponder { field.resignFirstResponder() }
  }

  final class Coordinator: NSObject, UITextFieldDelegate {
    var parent: ProfileNameField
    init(_ parent: ProfileNameField) { self.parent = parent }
    @objc func changed(_ field: UITextField) {
      var value = field.text ?? ""
      if value.first == " " { value.removeFirst(); field.text = value }
      parent.name = value
    }
    func textFieldDidBeginEditing(_ textField: UITextField) { parent.focused = true }
    func textFieldDidEndEditing(_ textField: UITextField) { parent.focused = false }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool { parent.onSubmit(); return false }
  }
}
