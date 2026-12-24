import Foundation

/// What My course resolves against: the grammar points (textbook mappings), the textbooks, the
/// courses on offer and the ids in the data.
public struct CourseContext: Sendable {
    public var points: [GrammarPoint]
    public var textbooks: [Textbook]
    public var catalogue: [CatalogueCourse]
    /// Ids of courses that were withdrawn. A course that is only missing from `catalogue` may not have
    /// loaded yet, and is not in here.
    public var withdrawn: Set<String>
    public var known: KnownItems

    public init(points: [GrammarPoint], textbooks: [Textbook], catalogue: [CatalogueCourse] = [],
                withdrawn: Set<String> = [], known: KnownItems) {
        self.points = points
        self.textbooks = textbooks
        self.catalogue = catalogue
        self.withdrawn = withdrawn
        self.known = known
    }
}
