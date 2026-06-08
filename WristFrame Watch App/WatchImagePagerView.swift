import SwiftUI

struct WatchImagePagerView: View {
    @StateObject private var store = ImageStore()
    @StateObject private var receiver = WatchImageReceiver()
    @FocusState private var crownFocused: Bool
    @State private var selectedIndex = 0
    @State private var crownValue = 0.0

    private var availableImages: [WatchImage] {
        store.images.filter { store.imageFileExists($0) }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if availableImages.isEmpty {
                Text("Add images on iPhone.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding()
            } else {
                imageView(for: availableImages[selectedIndex])
            }
        }
        .focusable(true)
        .focused($crownFocused)
        .digitalCrownRotation(
            $crownValue,
            from: 0,
            through: Double(max(availableImages.count - 1, 0)),
            by: 1,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onAppear {
            receiver.configure(store: store)
            selectedIndex = clampedIndex(store.library.lastSelectedIndex)
            crownValue = Double(selectedIndex)
            crownFocused = true
        }
        .onChange(of: crownValue) { _, newValue in
            let newIndex = clampedIndex(Int(newValue.rounded()))
            guard newIndex != selectedIndex else { return }
            selectedIndex = newIndex
            try? store.updateLastSelectedIndex(newIndex)
        }
        .onChange(of: availableImages) { _, _ in
            selectedIndex = clampedIndex(selectedIndex)
            crownValue = Double(selectedIndex)
            try? store.updateLastSelectedIndex(selectedIndex)
        }
    }

    private func imageView(for image: WatchImage) -> some View {
        Group {
            if let uiImage = UIImage(contentsOfFile: store.imageURL(for: image).path) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
            } else {
                Text("No Images")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func clampedIndex(_ index: Int) -> Int {
        guard !availableImages.isEmpty else { return 0 }
        return min(max(index, 0), availableImages.count - 1)
    }
}
