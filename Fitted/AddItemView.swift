import PhotosUI
import SwiftUI

/// Photo → background removal → editor. With `onPhoto`, hands the photo back instead (retake).
struct AddItemView: View {
    var onPhoto: ((CutoutResult) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var showCamera = false
    @State private var processing = false
    @State private var failed = false
    @State private var result: CutoutResult?

    var body: some View {
        NavigationStack {
            if let result {
                ItemEditor(cutout: result)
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
        .navigationTitle(onPhoto == nil ? "Add Item" : "New Photo")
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
