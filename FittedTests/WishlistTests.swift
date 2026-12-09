import Foundation
import Testing
@testable import Fitted

private func item(_ category: ClothingCategory, neutral: Bool = true, style: String = "Casual") -> Item {
    Item(id: UUID(), imageFile: "", category: category, colorHex: "#808080", isNeutral: neutral,
         styles: [style], warmth: .mid)
}

struct WishlistTests {
    @Test func goesWithOtherSlotsSharedStyleAndOneBoldColor() {
        let closet = [item(.top), item(.top, style: "Formal"), item(.bottom), item(.bottom, neutral: false),
                      item(.shoes), item(.onePiece)]
        // A neutral casual top: the casual bottoms and shoes, not the other tops or the one-piece.
        #expect(SuggestionEngine.goesWith(category: .top, isNeutral: true, styles: ["Casual"], closet: closet) == 3)
        // A bold top drops the bold bottom.
        #expect(SuggestionEngine.goesWith(category: .top, isNeutral: false, styles: ["Casual"], closet: closet) == 2)
        #expect(SuggestionEngine.goesWith(category: .top, isNeutral: true, styles: [], closet: closet) == 0)
    }

    @Test func wishlistAndLinkSync() throws {
        let wanted = item(.shoes)
        wanted.wishlist = true
        wanted.link = "https://example.com/shoe"
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ItemRow(wanted))) as! [String: Any]
        #expect(json["wishlist"] as? Bool == true)
        #expect(json["link"] as? String == "https://example.com/shoe")

        var bought = ItemRow(wanted)
        bought.wishlist = false
        bought.apply(to: wanted)
        #expect(!wanted.wishlist)
    }
}

struct WishlistMigrationTests {
    @Test func rowFromBeforeTheMigrationStillReads() throws {
        let json = """
        {"id":"\(UUID())","image_file":"a.png","category":"top","color_hex":"#000000","is_neutral":true,
         "styles":[],"warmth":"mid","name":null,"brand":null,"price_paid":null,"notes":null,
         "created_at":"2026-12-01T00:00:00Z","updated_at":"2026-12-01T00:00:00Z","deleted_at":null,
         "synced_at":"2026-12-01T00:00:00Z"}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let row = try decoder.decode(ItemRow.self, from: Data(json.utf8))
        let item = Item(id: row.id, imageFile: "", category: .top, colorHex: "", isNeutral: true, styles: [], warmth: .mid)
        row.apply(to: item)
        #expect(!item.wishlist && item.link == nil)
    }
}
