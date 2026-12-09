import LinkPresentation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Photo → background removal → editor. With `onPhoto`, hands the photo back instead (retake).
/// For the wishlist it can also take the picture from a pasted store link.
struct AddItemView: View {
    var onPhoto: ((CutoutResult) -> Void)?
    var wishlist = false
    var initialData: Data? // shared from another app: starts the cut-out straight away
    var initialLink: String?

    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var showCamera = false
    @State private var processing = false
    @State private var failed = false
    @State private var result: CutoutResult?
    @State private var preview: UIImage? // the photo being cut out, shown under the scan
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var link = ""
    @State private var title: String?
    @State private var linkFailed = false
    @State private var started = false

    var body: some View {
        NavigationStack {
            Group {
                if let result {
                    ItemEditor(cutout: result, wishlist: wishlist, link: link, name: title)
                } else {
                    chooser
                }
            }
            .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
        }
        .task {
            guard !started else { return }
            started = true
            if let initialLink { link = initialLink }
            if let initialData { await process(initialData) } else if initialLink != nil { await fetchLink() }
        }
        .haptic(.success, trigger: result != nil)
        .haptic(.error, trigger: failed)
    }

    private var chooser: some View {
        // Scrolls only when large text doesn't fit; otherwise stays centred.
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 16) {
                    Spacer()
                    if processing, let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .overlay { ScanLine() }
                            .clipShape(.rect(cornerRadius: 16))
                            .frame(maxHeight: 380)
                            .accessibilityHidden(true)
                        Text("Removing background…").foregroundStyle(.secondary)
                    } else if processing {
                        ProgressView("Getting picture…")
                    } else if wishlist {
                        Image(systemName: "bag")
                            .font(.largeTitle).imageScale(.large)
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
                            .font(.largeTitle).imageScale(.large)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        Text("Lay the item flat on a plain surface with good light.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                        if linkFailed {
                            Text("Couldn't get a picture from that link. Share a photo of the item instead.")
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.red)
                        }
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
                .padding()
                .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .disabled(processing)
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
        preview = UIImage(data: data)?.preparingThumbnail(of: CGSize(width: 900, height: 900))
        let output = await Task.detached(priority: .userInitiated) { Cutout.process(data) }.value
        processing = false
        preview = nil
        failed = output == nil
        if let onPhoto, let output {
            onPhoto(output)
            dismiss()
        } else {
            withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .smooth(duration: 0.5)) { result = output }
        }
    }
}

/// A soft light band passing over the photo while Vision works. With Reduce Motion, a gentle glow instead.
private struct ScanLine: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    var body: some View {
        GeometryReader { geo in
            if reduceMotion {
                Color.white.opacity(on ? 0.3 : 0.05)
            } else {
                LinearGradient(colors: [.clear, .white.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: geo.size.height * 0.35)
                    .offset(y: on ? geo.size.height : -geo.size.height * 0.35)
            }
        }
        .allowsHitTesting(false)
        .onAppear {
            let pass = reduceMotion ? Animation.easeInOut(duration: 1).repeatForever(autoreverses: true)
                                    : .easeInOut(duration: 1.4).repeatForever(autoreverses: false)
            withAnimation(pass) { on = true }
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
