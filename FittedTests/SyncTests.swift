import Foundation
import Testing
@testable import Fitted

struct SyncTests {
    private let now = Date.now

    @Test func newerChangeWins() {
        #expect(Sync.remoteWins(now, over: now.addingTimeInterval(-1)))
        #expect(!Sync.remoteWins(now.addingTimeInterval(-1), over: now))
        #expect(!Sync.remoteWins(now, over: now)) // our own row coming back is not re-applied
        #expect(Sync.remoteWins(now, over: nil)) // a row this phone lacks, e.g. after reinstall
    }

    @Test func deletedItemStaysDeleted() {
        let item = Item(id: UUID(), imageFile: "a.png", category: .top, colorHex: "#000000", isNeutral: true,
                        styles: [], warmth: .mid)
        item.softDelete()
        var stale = ItemRow(item)
        stale.deletedAt = nil
        stale.updatedAt = item.updatedAt.addingTimeInterval(-60) // an older, undeleted copy from another phone
        if Sync.remoteWins(stale.updatedAt, over: item.updatedAt) { stale.apply(to: item) }
        #expect(item.deletedAt != nil)
    }

    @Test func pulledRowIsNotPushedAgain() {
        let item = Item(id: UUID(), imageFile: "a.png", category: .top, colorHex: "#000000", isNeutral: true,
                        styles: [], warmth: .mid)
        var remote = ItemRow(item)
        remote.name = "Blue tee"
        remote.updatedAt = item.updatedAt.addingTimeInterval(60)
        remote.apply(to: item)
        #expect(item.name == "Blue tee" && !item.isDirty)
    }

    @Test func rowEncodesSnakeCaseWithExplicitNulls() throws {
        let item = Item(id: UUID(), imageFile: "a.png", category: .shoes, colorHex: "#000000", isNeutral: true,
                        styles: ["Casual"], warmth: .light)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ItemRow(item))) as! [String: Any]
        #expect(json["image_file"] as? String == "a.png")
        #expect(json["deleted_at"] is NSNull) // so an undelete clears the server's deleted_at
        #expect(json["synced_at"] == nil) // the server sets it
        #expect(json["user_id"] == nil) // the server fills in the signed-in user
    }
}
