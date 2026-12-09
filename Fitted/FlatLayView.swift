import SwiftUI

/// Cut-outs arranged like a styled flat-lay on a fixed 3:4 canvas, so pieces keep their proportions.
struct FlatLayView: View {
    let items: [Item]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let outerwear = items.contains { $0.categoryValue == .outerwear }
            ForEach(items) { item in
                if let image = ImageStore.load(item.imageFile) {
                    let box = Self.box(item.categoryValue, outerwear: outerwear)
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: box.width * geo.size.width, height: box.height * geo.size.height,
                               alignment: Self.alignment(item.categoryValue))
                        .position(x: box.midX * geo.size.width, y: box.midY * geo.size.height)
                        .zIndex(Self.layer(item.categoryValue))
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                }
            }
        }
        // A piece springs into its spot when it's added, and fades when it's taken off.
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .bouncy(duration: 0.4), value: items.map(\.id))
        .aspectRatio(3 / 4, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel(items.isEmpty ? "Empty outfit" : "Outfit: " + items.map(\.label).joined(separator: ", "))
    }

    /// Where a piece sits, as fractions of the canvas. Outerwear takes the left side and pushes the rest right.
    static func box(_ category: ClothingCategory, outerwear: Bool) -> CGRect {
        switch category {
        case .top: CGRect(x: outerwear ? 0.38 : 0.20, y: 0.02, width: outerwear ? 0.58 : 0.60, height: 0.44)
        case .bottom: CGRect(x: outerwear ? 0.42 : 0.25, y: 0.43, width: 0.50, height: 0.42)
        case .onePiece: CGRect(x: outerwear ? 0.36 : 0.18, y: 0.02, width: outerwear ? 0.60 : 0.64, height: 0.82)
        case .outerwear: CGRect(x: 0.01, y: 0.04, width: 0.52, height: 0.52)
        case .shoes: CGRect(x: outerwear ? 0.52 : 0.35, y: 0.83, width: 0.30, height: 0.16)
        case .accessory: CGRect(x: outerwear ? 0.10 : 0.76, y: outerwear ? 0.62 : 0.48, width: 0.22, height: 0.20)
        }
    }

    // Top and bottom hug the waistline so there is no gap between them.
    private static func alignment(_ category: ClothingCategory) -> Alignment {
        switch category {
        case .top: .bottom
        case .bottom, .shoes: .top
        default: .center
        }
    }

    private static func layer(_ category: ClothingCategory) -> Double {
        switch category {
        case .outerwear: 0
        case .bottom: 1
        case .top, .onePiece: 2
        case .shoes: 3
        case .accessory: 4
        }
    }

    #if DEBUG
    static func selfCheck() {
        for category in ClothingCategory.allCases {
            for outerwear in [false, true] {
                assert(CGRect(x: 0, y: 0, width: 1, height: 1).contains(box(category, outerwear: outerwear)))
            }
        }
    }
    #endif
}
