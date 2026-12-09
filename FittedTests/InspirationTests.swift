import Foundation
import Testing
import UIKit
@testable import Fitted

struct InspirationTests {
    @Test func photosAreShrunkTo1200Pixels() throws {
        let big = UIGraphicsImageRenderer(size: CGSize(width: 3000, height: 4000),
                                          format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
            .pngData { ctx in UIColor.blue.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 3000, height: 4000)) }
        let jpeg = try #require(ImageStore.jpeg(big))
        let image = try #require(UIImage(data: jpeg))
        #expect(image.size == CGSize(width: 900, height: 1200))
        #expect(ImageStore.jpeg(Data("not a photo".utf8)) == nil)
    }

    @Test func rowSyncsStylesAndDeletion() throws {
        let photo = Inspiration(id: UUID(), imageFile: "a.jpg")
        photo.styles = ["Casual"]
        photo.softDelete()
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(InspirationRow(photo))) as! [String: Any]
        #expect(json["image_file"] as? String == "a.jpg")
        #expect(json["styles"] as? [String] == ["Casual"])
        #expect(json["deleted_at"] != nil && json["synced_at"] == nil)

        let copy = Inspiration(id: photo.id, imageFile: "")
        InspirationRow(photo).apply(to: copy)
        #expect(copy.styles == ["Casual"] && copy.deletedAt != nil && !copy.isDirty)
    }
}
