import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct ShareView: View {
    let providers: [NSItemProvider]
    let done: () -> Void
    let cancel: () -> Void

    @State private var loading = true
    @State private var image: Data?
    @State private var preview: UIImage?
    @State private var link: URL?
    @State private var destination: SharedItem.Destination = .closet
    @State private var saved = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if saved {
                    ContentUnavailableView {
                        Label("Saved to Fitted", systemImage: "checkmark.circle")
                    } description: {
                        Text("Open Fitted to finish adding it to your \(destination.title).")
                    } actions: {
                        Button("Done", action: done).buttonStyle(.borderedProminent)
                    }
                } else if loading {
                    ProgressView()
                } else if image == nil, link == nil {
                    ContentUnavailableView("Nothing to add", systemImage: "questionmark.square.dashed",
                                           description: Text("Fitted can save photos and web links."))
                } else {
                    form
                }
            }
            .navigationTitle("Add to Fitted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !saved {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save", action: save).disabled(loading || !canSave)
                    }
                }
            }
        }
        .task { await load() }
    }

    private var form: some View {
        Form {
            Section {
                if let preview {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 220)
                        .accessibilityHidden(true)
                }
                if let link {
                    Label(link.host() ?? link.absoluteString, systemImage: "link")
                        .lineLimit(1)
                }
            }
            Section {
                Picker("Add to", selection: $destination) {
                    Label("Closet", systemImage: "tshirt").tag(SharedItem.Destination.closet)
                    Label("Wishlist", systemImage: "bag").tag(SharedItem.Destination.wishlist)
                    Label("Inspo", systemImage: "photo.on.rectangle.angled").tag(SharedItem.Destination.inspo)
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("Add to")
            } footer: {
                if destination == .inspo, image == nil {
                    Text("Inspo needs a photo. Share the picture itself, or pick Wishlist for a store link.")
                } else if let error {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
    }

    private var canSave: Bool { destination != .inspo || image != nil }

    private func save() {
        let item = SharedItem(destination: destination, link: link?.absoluteString, hasImage: image != nil)
        do {
            try ShareInbox.add(item, image: image)
            saved = true
        } catch {
            self.error = "Couldn't save: \(error.localizedDescription)"
        }
    }

    private func load() async {
        defer { loading = false }
        for provider in providers {
            if image == nil, provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                image = await provider.data(for: .image)
            }
            if link == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
               let url = await provider.url(), !url.isFileURL {
                link = url
            }
        }
        if let image { preview = Self.thumbnail(image) }
        // A store link is most likely something to buy; a photo most likely something you own.
        destination = image == nil ? .wishlist : .closet
    }

    /// A small preview without decoding the full photo, which share extensions have little memory for.
    private static func thumbnail(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 600,
              ] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: cg)
    }
}

@MainActor private extension NSItemProvider {
    func data(for type: UTType) async -> Data? {
        await withCheckedContinuation { done in
            _ = loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in done.resume(returning: data) }
        }
    }

    func url() async -> URL? {
        await withCheckedContinuation { done in
            _ = loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url) }
        }
    }
}
