import SwiftUI
import UIKit

struct AccountAvatarImage<Placeholder: View>: View {
  let url: URL
  @ViewBuilder var placeholder: () -> Placeholder
  @State private var localImage: UIImage?

  var body: some View {
    Group {
      if url.isFileURL {
        if let localImage { Image(uiImage: localImage).resizable().scaledToFill() }
        else { placeholder() }
      } else {
        AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { placeholder() }
      }
    }
    .task(id: url) {
      localImage = url.isFileURL ? UIImage(contentsOfFile: url.path) : nil
    }
  }
}
