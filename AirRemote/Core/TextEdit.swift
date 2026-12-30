/// The smallest edit at the end of a text that turns one string into another.
///
/// The TV can only delete from the end and append, so when autocorrect or
/// dictation changes an earlier word, everything after it is typed again.
struct TextEdit: Hashable, Sendable {
    var deletions: Int
    var insertion: String

    init(from old: String, to new: String) {
        let shared = old.commonPrefix(with: new).count
        deletions = old.count - shared
        insertion = String(new.dropFirst(shared))
    }

    var isEmpty: Bool { deletions == 0 && insertion.isEmpty }
}

private extension String {
    func commonPrefix(with other: String) -> Substring {
        var a = startIndex, b = other.startIndex
        while a < endIndex, b < other.endIndex, self[a] == other[b] {
            formIndex(after: &a)
            other.formIndex(after: &b)
        }
        return self[..<a]
    }
}
