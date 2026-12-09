import PhotosUI
import SwiftData
import SwiftUI

/// Outfit photos you like, imported from Photos and tagged by style.
struct InspirationView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Inspiration> { $0.deletedAt == nil }, sort: \Inspiration.createdAt, order: .reverse)
    private var photos: [Inspiration]
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]

    @State private var picked: [PhotosPickerItem] = []
    @State private var importing = 0
    @State private var failed = 0
    @State private var style: String? // nil: all; "": untagged
    @State private var editing: Inspiration?

    private var filtered: [Inspiration] {
        guard let style else { return photos }
        return photos.filter { style.isEmpty ? $0.styles.isEmpty : $0.styles.contains(style) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if photos.isEmpty, importing == 0 {
                    ContentUnavailableView("No inspiration yet", systemImage: "photo.on.rectangle.angled",
                                           description: Text("Tap + to import outfit photos you like from Photos."))
                } else if filtered.isEmpty {
                    ContentUnavailableView {
                        Label("No photos tagged \(style?.isEmpty == false ? style! : "yet")", systemImage: "tag")
                    } actions: {
                        Button("Show All") { style = nil }
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 4)], spacing: 4) {
                            ForEach(filtered) { photo in
                                Button { editing = photo } label: { thumb(photo) }
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if importing > 0 {
                    ProgressView("Importing \(importing) photo\(importing == 1 ? "" : "s")…")
                        .padding().background(.bar, in: .capsule)
                } else if failed > 0 {
                    Text("\(failed) photo\(failed == 1 ? "" : "s") couldn't be read.")
                        .font(.footnote).padding().background(.bar, in: .capsule)
                }
            }
            .navigationTitle(style.map { $0.isEmpty ? "Untagged" : $0 } ?? "Inspiration")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { filterMenu }
                ToolbarItem(placement: .topBarTrailing) {
                    PhotosPicker(selection: $picked, maxSelectionCount: 20, matching: .images) {
                        Label("Import Photos", systemImage: "plus")
                    }
                    .disabled(importing > 0)
                }
            }
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                picked = []
                Task { await importPhotos(items) }
            }
            .sheet(item: $editing) { photo in
                InspirationDetail(photo: photo, styles: allStyles(customStyles))
            }
        }
    }

    private func thumb(_ photo: Inspiration) -> some View {
        Color(.secondarySystemBackground)
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let image = ImageStore.load(photo.imageFile) {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .clipped()
            .overlay(alignment: .bottomLeading) {
                if photo.styles.isEmpty {
                    Label("Untagged", systemImage: "tag")
                        .font(.caption2).padding(4).background(.thinMaterial, in: .capsule).padding(4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(photo.styles.isEmpty ? "Untagged photo" : "Photo, \(photo.styles.formatted())")
    }

    private var filterMenu: some View {
        Menu {
            Picker("Style", selection: $style) {
                Text("All Photos").tag(String?.none)
                Text("Untagged").tag(Optional(""))
                ForEach(allStyles(customStyles), id: \.self) { Text($0).tag(Optional($0)) }
            }
        } label: {
            Label("Filter", systemImage: style == nil ? "line.3.horizontal.decrease.circle"
                                                      : "line.3.horizontal.decrease.circle.fill")
        }
    }

    private func importPhotos(_ items: [PhotosPickerItem]) async {
        importing = items.count
        failed = 0
        for item in items {
            defer { importing -= 1 }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  await Inspiration.add(data, to: context)
            else {
                failed += 1
                continue
            }
        }
    }
}

extension Inspiration {
    /// Saves a photo as a new inspiration. False if the photo can't be read.
    @MainActor static func add(_ data: Data, to context: ModelContext) async -> Bool {
        let id = UUID()
        // Shrinking a full photo is slow, so it runs off the main thread.
        guard let jpeg = await Task.detached(priority: .userInitiated, operation: { ImageStore.jpeg(data) }).value,
              let file = try? ImageStore.save(jpeg, id: id, ext: "jpg")
        else { return false }
        context.insert(Inspiration(id: id, imageFile: file))
        return true
    }
}

/// One photo, big, with its style tags. Changes save as you tap.
private struct InspirationDetail: View {
    @Environment(\.dismiss) private var dismiss
    let photo: Inspiration
    let styles: [String]
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let image = ImageStore.load(photo.imageFile) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 420)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                Section("Style") {
                    ForEach(styles, id: \.self) { style in
                        let on = photo.styles.contains(style)
                        Button {
                            photo.styles = on ? photo.styles.filter { $0 != style } : (photo.styles + [style]).sorted()
                            photo.updatedAt = .now
                            photo.isDirty = true
                        } label: {
                            HStack {
                                Text(style).foregroundStyle(Color.primary)
                                Spacer()
                                if on { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Section {
                    Button("Delete Photo", role: .destructive) { confirmDelete = true }
                } footer: {
                    Text("Deletes it from Fitted only. The original stays in your Photos.")
                }
            }
            .navigationTitle("Inspiration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .haptic(.warning, trigger: confirmDelete) { !$0 && $1 }
            .confirmationDialog("Delete this photo?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    photo.softDelete()
                    ImageStore.delete(photo.imageFile)
                    dismiss()
                }
            }
        }
    }
}
