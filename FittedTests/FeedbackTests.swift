import AVFoundation
import Testing
@testable import Fitted

struct FeedbackTests {
    @Test func everySoundShipsWithTheAppAndIsShort() throws {
        for sound in Sound.allCases {
            let url = try #require(sound.url, "\(sound.rawValue).caf is missing from the app")
            let player = try AVAudioPlayer(contentsOf: url)
            #expect(player.duration < 1, "\(sound.rawValue) should be a short blip")
        }
    }
}
