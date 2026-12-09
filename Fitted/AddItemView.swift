import LinkPresentation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Photo → background removal → editor. With `onPhoto`, hands the photo back instead (retake).
/// For the wishlist it can also take the picture from a pasted store link.
struct AddItemView: View {
    var onPhoto: ((CutoutResult) -> Void)?
    var wishlist = false

    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var showCamera = false
    @State private var processing = false
    @State private var failed = false
    @State private var result: CutoutResult?
    @State private var link = ""
    @State private var title: String?
    @State private var linkFailed = false

    var body: some View {
        NavigationStack {
            if let result {
                ItemEditor(cutout: result, wishlist: wishlist, link: link, name: title)
            } else {
                chooser
            }
        }
    }

    private var chooser: some View {
        VStack(spacing: 16) {
            Spacer()
            if processing {
                ProgressView("Removing background…")
            } else if wishlist {
                Image(systemName: "bag")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("Paste a link to the item in an online store, or use a screenshot of it.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                TextField("Store link", text: $link)
                    .textFieldStyle(.roundedBorder)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit { Task { await fetchLink() } }
                Button("Get Picture", systemImage: "link") { Task { await fetchLink() } }
                    .disabled(storeURL == nil)
                if linkFailed {
                    Text("Couldn't get a picture from that link. Take a screenshot of the item and choose it from Photos.")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.red)
                }
                if failed {
                    Text("Couldn't read that photo. Try another one.")
                        .foregroundStyle(.red)
                }
            } else {
                Image(systemName: "tshirt")
                    .font(.system(size: 56))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("Lay the item flat on a plain surface with good light.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                if failed {
                    Text("Couldn't read that photo. Try another one.")
                        .foregroundStyle(.red)
                }
            }
            Spacer()
            if CameraPicker.isAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label("Take Photo", systemImage: "camera").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Choose from Photos", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .disabled(processing)
        .padding()
        .navigationTitle(onPhoto != nil ? "New Photo" : wishlist ? "Add to Wishlist" : "Add Item")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                if let data = image.jpegData(compressionQuality: 0.9) { Task { await process(data) } }
            }
            .ignoresSafeArea()
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    await process(data)
                } else {
                    failed = true
                }
            }
        }
    }

    private var storeURL: URL? {
        guard let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(url.scheme?.lowercased()) else { return nil }
        return url
    }

    /// The store page's preview picture and title, the same way Messages builds a link preview.
    private func fetchLink() async {
        guard let url = storeURL else { return }
        processing = true
        linkFailed = false
        defer { processing = false }
        guard let metadata = try? await LPMetadataProvider().startFetchingMetadata(for: url),
              let provider = metadata.imageProvider,
              let data = try? await provider.imageData()
        else {
            linkFailed = true
            return
        }
        link = (metadata.url ?? url).absoluteString
        title = metadata.title
        await process(data)
    }

    private func process(_ data: Data) async {
        processing = true
        failed = false
        let output = await Task.detached(priority: .userInitiated) { Cutout.process(data) }.value
        processing = false
        failed = output == nil
        if let onPhoto, let output {
            onPhoto(output)
            dismiss()
        } else {
            result = output
        }
    }
}

private extension NSItemProvider {
    func imageData() async throws -> Data {
        try await withCheckedThrowingContinuation { done in
            _ = loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, error in
                if let data { done.resume(returning: data) } else { done.resume(throwing: error ?? URLError(.cannotDecodeContentData)) }
            }
        }
    }
}
