import ImagePlayground
import SwiftData
import SwiftUI

/// One saved outfit: your clothes, an optional AI picture of them worn, and "Wearing This".
struct OutfitCard: View {
    @Environment(\.modelContext) private var context
    @Environment(\.supportsImagePlayground) private var supportsAI

    let outfit: Outfit
    let pieces: [Item]
    let worn: Bool

    @State private var showAI = false
    @State private var creating = false
    @State private var source: Image?
    @State private var saveFailed = false
    @State private var wears = 0 // haptic trigger

    private var render: UIImage? { outfit.renderFile.flatMap(ImageStore.load) }

    private var prompt: String {
        "Full-body photo of a person wearing this outfit: "
            + pieces.map { $0.label.lowercased() }.formatted(.list(type: .and))
    }

    var body: some View {
        VStack(spacing: 12) {
            if let render {
                Picker("Show", selection: $showAI) {
                    Text("Clothes").tag(false)
                    Text("AI Picture").tag(true)
                }
                .pickerStyle(.segmented)
                if showAI {
                    Image(uiImage: render).resizable().scaledToFit().frame(height: 320)
                        .accessibilityLabel("AI picture of this outfit")
                    Text("AI picture. Your clothes may look different.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    FlatLayView(items: pieces).frame(height: 320).lookPanel()
                }
            } else {
                FlatLayView(items: pieces).frame(height: 320).lookPanel()
            }

            if !Outfit.isComplete(Set(pieces.map(\.categoryValue))) {
                Text("Part of this outfit was deleted from your closet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                HStack {
                    Button {
                        context.insert(WearLog(itemIDs: outfit.itemIDs))
                        wears += 1
                        Sound.done.play()
                    } label: {
                        Label(worn ? "Worn Today" : "Wearing This", systemImage: worn ? "checkmark" : "hanger")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(InkButtonStyle()) // keeps the tap on the button, not the whole row
                    .disabled(worn)
                    .haptic(.success, trigger: wears)
                    if supportsAI {
                        Button(outfit.renderFile == nil ? "AI Picture" : "New AI Picture", action: createPicture)
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                    }
                }
            }
        }
        .imagePlaygroundSheet(isPresented: $creating, concepts: [.text(prompt)], sourceImage: source,
                              onCompletion: keep)
        .alert("Couldn't save the picture", isPresented: $saveFailed) { Button("OK") {} }
    }

    private func createPicture() {
        let renderer = ImageRenderer(content: FlatLayView(items: pieces).frame(width: 768, height: 1024)
            .background(Color.white))
        source = renderer.uiImage.map(Image.init(uiImage:))
        creating = true
    }

    /// Apple hands back a temporary file, so copy it before it disappears.
    private func keep(_ url: URL) {
        guard let data = try? Data(contentsOf: url), let png = UIImage(data: data)?.pngData(),
              let file = try? ImageStore.save(png, id: UUID()) else {
            saveFailed = true
            return
        }
        if let old = outfit.renderFile { ImageStore.delete(old) }
        outfit.renderFile = file
        outfit.updatedAt = .now
        outfit.isDirty = true
        showAI = true
    }
}
