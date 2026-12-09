import SwiftData
import SwiftUI

/// Editable copy of an item, so Cancel leaves the saved item untouched.
struct ItemDraft {
    var png: Data?
    var image: UIImage?
    var category: ClothingCategory = .top
    var colorHex: String
    var isNeutral: Bool
    var styles: Set<String> = []
    var warmth: Warmth = .mid
    var name = ""
    var brand = ""
    var pricePaid: Double?
    var notes = ""
    var wishlist = false
    var link = ""

    init(cutout: CutoutResult) {
        png = cutout.png
        image = UIImage(data: cutout.png)
        colorHex = cutout.hex
        isNeutral = ColorInfo.guessNeutral(cutout.hex)
    }

    @MainActor init(item: Item) {
        image = ImageStore.load(item.imageFile)
        category = item.categoryValue
        colorHex = item.colorHex
        isNeutral = item.isNeutral
        styles = Set(item.styles)
        warmth = item.warmthValue
        name = item.name ?? ""
        brand = item.brand ?? ""
        pricePaid = item.pricePaid
        notes = item.notes ?? ""
        wishlist = item.wishlist
        link = item.link ?? ""
    }

    mutating func setPhoto(_ cutout: CutoutResult) {
        png = cutout.png
        image = UIImage(data: cutout.png)
        colorHex = cutout.hex
        isNeutral = ColorInfo.guessNeutral(cutout.hex)
    }

    /// Turns the photo 90° clockwise.
    mutating func rotate() {
        guard let old = image else { return }
        let size = CGSize(width: old.size.height, height: old.size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = old.scale
        format.preferredRange = .standard
        let turned = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            ctx.cgContext.translateBy(x: size.width, y: 0)
            ctx.cgContext.rotate(by: .pi / 2)
            old.draw(at: .zero)
        }
        image = turned
        png = turned.pngData()
    }
}

struct ItemEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<CustomStyle> { $0.deletedAt == nil }, sort: \CustomStyle.name)
    private var customStyles: [CustomStyle]
    @Query(filter: #Predicate<WearLog> { $0.deletedAt == nil }) private var logs: [WearLog]
    @Query(filter: #Predicate<Item> { $0.deletedAt == nil && $0.wishlist == false }) private var closet: [Item]

    private let item: Item?
    @State private var cutOut: Bool
    @State private var retaking = false
    @State private var draft: ItemDraft
    @State private var newStyle = ""
    @State private var confirmDelete = false
    @State private var saveError: String?

    init(item: Item) {
        self.item = item
        _cutOut = State(initialValue: true)
        _draft = State(initialValue: ItemDraft(item: item))
    }

    init(cutout: CutoutResult, wishlist: Bool = false, link: String = "", name: String? = nil) {
        self.item = nil
        _cutOut = State(initialValue: cutout.didCutOut)
        var draft = ItemDraft(cutout: cutout)
        draft.wishlist = wishlist
        draft.link = link
        draft.name = name ?? ""
        _draft = State(initialValue: draft)
    }

    private var styleNames: [String] { allStyles(customStyles) }

    private var color: Binding<Color> {
        Binding(get: { Color(uiColor: ColorInfo.uiColor(draft.colorHex)) },
                set: { draft.colorHex = ColorInfo.hex(UIColor($0)) })
    }

    var body: some View {
        Form {
            Section {
                if let image = draft.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 240)
                        .accessibilityHidden(true)
                }
                if !cutOut {
                    Label("Couldn't separate the item from the background. Try a plain surface.",
                          systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button("Rotate Photo", systemImage: "rotate.right") { draft.rotate() }
                    .disabled(draft.image == nil)
                Button("Retake Photo", systemImage: "camera.rotate") { retaking = true }
            }

            Section("Category") {
                Picker("Category", selection: $draft.category) {
                    ForEach(ClothingCategory.allCases) { Text($0.title).tag($0) }
                }
            }

            Section("Color") {
                ColorPicker(selection: color, supportsOpacity: false) {
                    LabeledContent("Color", value: ColorInfo.name(draft.colorHex))
                }
                Toggle("Neutral (goes with anything)", isOn: $draft.isNeutral)
            }

            Section {
                ForEach(styleNames, id: \.self) { style in
                    Button {
                        if draft.styles.contains(style) { draft.styles.remove(style) } else { draft.styles.insert(style) }
                    } label: {
                        HStack {
                            Text(style).foregroundStyle(Color.primary)
                            Spacer()
                            if draft.styles.contains(style) { Image(systemName: "checkmark").foregroundStyle(.tint) }
                        }
                    }
                    .accessibilityAddTraits(draft.styles.contains(style) ? .isSelected : [])
                }
                HStack {
                    TextField("Add your own style", text: $newStyle)
                        .onSubmit(addStyle)
                    Button("Add", action: addStyle)
                        .buttonStyle(.borderless) // otherwise the whole row acts as the button and the field can't focus
                        .disabled(newStyle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Style")
            } footer: {
                if draft.styles.isEmpty { Text("Pick at least one style so this item shows up in suggestions.") }
            }

            Section("Warmth") {
                Picker("Warmth", selection: $draft.warmth) {
                    ForEach(Warmth.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            if draft.wishlist {
                Section {
                    LabeledContent("Goes with", value: "\(goesWith) items you own")
                    Button("I Bought It", systemImage: "bag.badge.plus") {
                        draft.wishlist = false
                        save()
                    }
                    .disabled(draft.styles.isEmpty)
                } footer: {
                    Text("Moves it into your closet. The price becomes the price paid.")
                }
            }

            Section("Details (optional)") {
                TextField("Name", text: $draft.name)
                TextField("Brand", text: $draft.brand)
                if draft.wishlist {
                    TextField("Store link", text: $draft.link)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if let url = URL(string: draft.link), ["http", "https"].contains(url.scheme?.lowercased()) {
                        Link("Open Store Page", destination: url)
                    }
                }
                TextField(draft.wishlist ? "Price" : "Price paid", value: $draft.pricePaid,
                          format: .currency(code: Locale.current.currency?.identifier ?? "USD"))
                    .keyboardType(.decimalPad)
                TextField("Notes", text: $draft.notes, axis: .vertical)
            }

            if let item, !draft.wishlist {
                let wears = WearLog.wearCounts(logs)[item.id] ?? 0
                Section {
                    LabeledContent("Times worn", value: wears.formatted())
                    if draft.pricePaid != nil {
                        LabeledContent("Cost per wear", value: Item.costPerWear(price: draft.pricePaid, wears: wears)
                            .map(Item.money) ?? "Not worn yet")
                    }
                } header: {
                    Text("Wear")
                } footer: {
                    if draft.pricePaid == nil { Text("Add the price paid to see the cost per wear.") }
                }
            }

            if item != nil {
                Section {
                    Button("Delete Item", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .sheet(isPresented: $retaking) {
            AddItemView { cutout in
                draft.setPhoto(cutout)
                cutOut = cutout.didCutOut
            }
        }
        .navigationTitle(draft.wishlist ? "Wishlist Item" : item == nil ? "New Item" : "Edit Item")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).disabled(draft.styles.isEmpty)
            }
        }
        .haptic(.warning, trigger: confirmDelete) { !$0 && $1 }
        .confirmationDialog("Delete this item?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: delete)
        }
        .alert("Couldn't save", isPresented: Binding(get: { saveError != nil }, set: { if !$0 { saveError = nil } })) {
            Button("OK") {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private var goesWith: Int {
        SuggestionEngine.goesWith(category: draft.category, isNeutral: draft.isNeutral, styles: draft.styles,
                                  closet: closet)
    }

    private func addStyle() {
        let name = newStyle.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if !styleNames.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
            context.insert(CustomStyle(name: name))
        }
        draft.styles.insert(styleNames.first { $0.caseInsensitiveCompare(name) == .orderedSame } ?? name)
        newStyle = ""
    }

    private func save() {
        // A changed photo always gets a new filename, so views showing the old one reload.
        let id = UUID()
        var newFile: String?
        if let png = draft.png {
            do {
                newFile = try ImageStore.save(png, id: id)
            } catch {
                saveError = error.localizedDescription
                return
            }
        }
        let target: Item
        if let item {
            target = item
            if let newFile {
                ImageStore.delete(item.imageFile)
                item.imageFile = newFile
            }
        } else {
            guard let newFile else { return }
            target = Item(id: id, imageFile: newFile, category: draft.category, colorHex: draft.colorHex,
                          isNeutral: draft.isNeutral, styles: [], warmth: draft.warmth)
            context.insert(target)
        }
        target.category = draft.category.rawValue
        target.colorHex = draft.colorHex
        target.isNeutral = draft.isNeutral
        target.styles = draft.styles.sorted()
        target.warmth = draft.warmth.rawValue
        target.name = draft.name.nilIfBlank
        target.brand = draft.brand.nilIfBlank
        target.pricePaid = draft.pricePaid
        target.notes = draft.notes.nilIfBlank
        target.wishlist = draft.wishlist
        target.link = draft.link.nilIfBlank
        target.updatedAt = .now
        target.isDirty = true
        dismiss()
    }

    private func delete() {
        guard let item else { return }
        item.softDelete()
        ImageStore.delete(item.imageFile)
        dismiss()
    }
}

private extension String {
    var nilIfBlank: String? {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
