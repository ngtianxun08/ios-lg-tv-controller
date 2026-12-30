import Testing
@testable import AirRemote

@Suite struct TextEditTests {
    @Test(arguments: [
        ("", "h", 0, "h"),
        ("hel", "hello", 0, "lo"),
        ("hello", "hell", 1, ""),
        ("teh ", "the ", 3, "he "),
        ("same", "same", 0, ""),
        ("abc", "", 3, ""),
        ("你好", "你们", 1, "们"),
        ("ok 👍🏽", "ok ", 1, ""),
    ])
    func findsTheSmallestEdit(old: String, new: String, deletions: Int, insertion: String) {
        let edit = TextEdit(from: old, to: new)
        #expect(edit.deletions == deletions)
        #expect(edit.insertion == insertion)
        #expect(String(old.dropLast(edit.deletions)) + edit.insertion == new)
        #expect(edit.isEmpty == (old == new))
    }
}
