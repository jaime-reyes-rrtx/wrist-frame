//
//  ContentView.swift
//  WristFrame
//
//  Created by Jaime A Reyes on 6/7/26.
//

import SwiftUI
import PhotosUI
import UIKit

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = ImageStore()
    @StateObject private var syncManager = WatchSyncManager.shared
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var pendingImages: [EditableImage] = []
    @State private var editingImage: EditableImage?
    @State private var showingPhotosPicker = false
    @State private var errorMessage: String?

    private let columns = [
        GridItem(.adaptive(minimum: 120), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if store.images.isEmpty {
                    ContentUnavailableView(
                        "No Images",
                        systemImage: "applewatch",
                        description: Text("Add or share images to frame them for Apple Watch.")
                    )
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(store.images) { image in
                                WatchImageThumbnail(
                                    imageURL: store.imageURL(for: image),
                                    onDelete: {
                                        delete(image)
                                    }
                                )
                            }
                        }
                        .padding()
                    }
                }
            }
            .navigationTitle("WristFrame")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        syncManager.syncLibrary()
                    } label: {
                        Label("Sync to Watch", systemImage: "arrow.triangle.2.circlepath")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingPhotosPicker = true
                    } label: {
                        Label("Add Image", systemImage: "plus")
                    }
                }
            }
            .photosPicker(
                isPresented: $showingPhotosPicker,
                selection: $selectedItems,
                maxSelectionCount: 20,
                matching: .images
            )
            .onChange(of: selectedItems) { _, newItems in
                Task {
                    await importPhotosPickerItems(newItems)
                }
            }
            .sheet(item: $editingImage) { editableImage in
                ImageEditorView(image: editableImage.image) { data in
                    saveRenderedImage(data)
                } onCancel: {
                    showNextPendingImage()
                }
            }
            .alert("WristFrame", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear {
                syncManager.configure(store: store)
                importSharedInboxImages()
            }
            .onOpenURL { _ in
                importSharedInboxImages()
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .active {
                    importSharedInboxImages()
                }
            }
        }
    }

    private func importPhotosPickerItems(_ items: [PhotosPickerItem]) async {
        selectedItems = []

        var loadedImages: [UIImage] = []
        for item in items {
            do {
                if let data = try await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    loadedImages.append(image)
                }
            } catch {
                errorMessage = "Could not load one of the selected images."
            }
        }

        queue(images: loadedImages)
    }

    private func importSharedInboxImages() {
        do {
            let images = try store.consumeSharedInboxImages().compactMap(UIImage.init(data:))
            queue(images: images)
        } catch {
            errorMessage = "Could not import shared images."
        }
    }

    private func queue(images: [UIImage]) {
        guard !images.isEmpty else { return }
        pendingImages.append(contentsOf: images.map(EditableImage.init(image:)))
        if editingImage == nil {
            showNextPendingImage()
        }
    }

    private func showNextPendingImage() {
        if pendingImages.isEmpty {
            editingImage = nil
        } else {
            editingImage = pendingImages.removeFirst()
        }
    }

    private func saveRenderedImage(_ data: Data) {
        do {
            _ = try store.saveRenderedImage(data: data)
            syncManager.syncLibrary()
            showNextPendingImage()
        } catch {
            errorMessage = "Could not save the framed image."
        }
    }

    private func delete(_ image: WatchImage) {
        do {
            try store.delete(image)
            syncManager.syncLibrary()
        } catch {
            errorMessage = "Could not delete the image."
        }
    }
}

private struct EditableImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

private struct WatchImageThumbnail: View {
    let imageURL: URL
    let onDelete: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                if let uiImage = UIImage(contentsOfFile: imageURL.path) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: "photo")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(410.0 / 502.0, contentMode: .fit)
            .background(Color.black)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.caption)
                    .padding(8)
                    .background(.thinMaterial, in: Circle())
            }
            .buttonStyle(.plain)
            .padding(6)
        }
    }
}
