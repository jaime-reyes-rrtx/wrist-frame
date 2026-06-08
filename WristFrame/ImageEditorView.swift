import SwiftUI
import UIKit

struct ImageEditorView: View {
    let image: UIImage
    let onSave: (Data) -> Void
    let onCancel: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var rotation: Angle = .zero
    @State private var lastRotation: Angle = .zero

    private let targetAspectRatio = WatchFrameConstants.targetPixelSize.width / WatchFrameConstants.targetPixelSize.height

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let frameSize = cropFrameSize(in: proxy.size)

                VStack(spacing: 16) {
                    Spacer(minLength: 0)

                    cropView(frameSize: frameSize)

                    VStack(spacing: 12) {
                        Slider(value: $scale, in: 0.5...6) {
                            Text("Zoom")
                        }
                        .onChange(of: scale) { _, newValue in
                            lastScale = newValue
                        }

                        HStack {
                            Button("Reset") {
                                reset()
                            }

                            Spacer()

                            Button {
                                rotation -= .degrees(90)
                                lastRotation = rotation
                            } label: {
                                Label("Rotate Left", systemImage: "rotate.left")
                            }

                            Button {
                                rotation += .degrees(90)
                                lastRotation = rotation
                            } label: {
                                Label("Rotate Right", systemImage: "rotate.right")
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") {
                            dismiss()
                            onCancel()
                        }
                    }

                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            if let data = renderImage(displayFrameSize: frameSize) {
                                dismiss()
                                onSave(data)
                            }
                        }
                    }
                }
                .navigationTitle("Frame Image")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
    }

    private func cropView(frameSize: CGSize) -> some View {
        Image(uiImage: image)
            .resizable()
            .aspectRatio(contentMode: .fill)
            .frame(width: frameSize.width, height: frameSize.height)
            .scaleEffect(scale)
            .rotationEffect(rotation)
            .offset(offset)
            .frame(width: frameSize.width, height: frameSize.height)
            .clipped()
            .background(Color.black)
            .overlay {
                Rectangle()
                    .stroke(.white.opacity(0.7), lineWidth: 1)
            }
            .gesture(dragGesture)
            .simultaneousGesture(zoomGesture)
            .simultaneousGesture(rotationGesture)
            .accessibilityLabel("Apple Watch Ultra 2 crop frame")
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                offset = CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                )
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = min(max(lastScale * value, 0.5), 6)
            }
            .onEnded { _ in
                lastScale = scale
            }
    }

    private var rotationGesture: some Gesture {
        RotationGesture()
            .onChanged { value in
                rotation = lastRotation + value
            }
            .onEnded { _ in
                lastRotation = rotation
            }
    }

    private func cropFrameSize(in availableSize: CGSize) -> CGSize {
        let horizontalPadding: CGFloat = 32
        let controlsHeight: CGFloat = 150
        let maxWidth = max(120, availableSize.width - horizontalPadding)
        let maxHeight = max(160, availableSize.height - controlsHeight)

        var width = min(maxWidth, maxHeight * targetAspectRatio)
        var height = width / targetAspectRatio
        if height > maxHeight {
            height = maxHeight
            width = height * targetAspectRatio
        }
        return CGSize(width: width, height: height)
    }

    private func reset() {
        offset = .zero
        lastOffset = .zero
        scale = 1
        lastScale = 1
        rotation = .zero
        lastRotation = .zero
    }

    private func renderImage(displayFrameSize: CGSize) -> Data? {
        let targetSize = WatchFrameConstants.targetPixelSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
        return renderer.pngData { context in
            UIColor.black.setFill()
            context.fill(CGRect(origin: .zero, size: targetSize))

            let cgContext = context.cgContext
            cgContext.saveGState()

            let offsetScale = targetSize.width / displayFrameSize.width
            cgContext.translateBy(
                x: targetSize.width / 2 + offset.width * offsetScale,
                y: targetSize.height / 2 + offset.height * offsetScale
            )
            cgContext.rotate(by: CGFloat(rotation.radians))
            cgContext.scaleBy(x: scale, y: scale)

            let drawSize = aspectFillSize(imageSize: image.size, targetSize: targetSize)
            let drawRect = CGRect(
                x: -drawSize.width / 2,
                y: -drawSize.height / 2,
                width: drawSize.width,
                height: drawSize.height
            )
            image.draw(in: drawRect)

            cgContext.restoreGState()
        }
    }

    private func aspectFillSize(imageSize: CGSize, targetSize: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return targetSize
        }

        let imageRatio = imageSize.width / imageSize.height
        let targetRatio = targetSize.width / targetSize.height
        if imageRatio > targetRatio {
            let height = targetSize.height
            return CGSize(width: height * imageRatio, height: height)
        } else {
            let width = targetSize.width
            return CGSize(width: width, height: width / imageRatio)
        }
    }
}
