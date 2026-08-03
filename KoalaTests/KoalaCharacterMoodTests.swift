import XCTest
@testable import Koala

final class KoalaCharacterMoodTests: XCTestCase {
    func testExistingRiveStateMappingsRemainUnchanged() {
        let expectedMappings: [(KoalaCharacterMood, String, String)] = [
            (.talking, "Koala_Talking_Head", "Talking State"),
            (.idle, "Koala_Idle", "Idle State"),
            (.sleepy, "Koala_sleepy", "Sleeping State"),
            (.tired, "Koala_Tired", "Tired/Exgaysted State"),
            (.victory, "Celebration_Victory", "Celebration/Victory"),
            (.crying, "Koala_crying", "Koala_crying"),
            (.wakeUp, "Wake_up_morning Scene", "Wake_up_morning Scene"),
            (.proud, "Proud_ scene", "Proude_scene"),
            (.sleeping, "Sleeping_position", "Sleeping"),
        ]

        for (mood, artboardName, animationName) in expectedMappings {
            XCTAssertEqual(mood.artboardName, artboardName)
            XCTAssertEqual(mood.animationName, animationName)
        }
    }

    func testPlusRevealUsesTheProvenVictoryAnimation() {
        XCTAssertEqual(KoalaCharacterMood.plusReveal.artboardName, KoalaCharacterMood.victory.artboardName)
        XCTAssertEqual(KoalaCharacterMood.plusReveal.animationName, KoalaCharacterMood.victory.animationName)
        XCTAssertEqual(
            KoalaCharacterMood.plusReveal.visualCenterCorrection,
            KoalaCharacterMood.victory.visualCenterCorrection
        )
    }
}
