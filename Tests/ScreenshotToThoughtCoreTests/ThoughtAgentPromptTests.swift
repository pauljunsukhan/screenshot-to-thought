import XCTest
@testable import ScreenshotToThoughtCore

final class ThoughtAgentPromptTests: XCTestCase {
  func testPromptUsesTasteProfileAndDemandsJSON() {
    let prompt = ThoughtAgentPrompt.render(tasteProfile: "Paul cares about agent workflows and research taste.")

    XCTAssertTrue(prompt.contains("Inspect the attached image directly"))
    XCTAssertTrue(prompt.contains("Paul cares about agent workflows"))
    XCTAssertTrue(prompt.contains("Return only one JSON object"))
    XCTAssertTrue(prompt.contains("Allowed categories"))
  }
}
