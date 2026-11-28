import Foundation
import LocalBookCore

/// Runs the research bench: every fixture question through the plain answer path (`localAnswer`, the one-retrieval
/// answer with its second look) and through the deep pipeline (`deepAnswer`), both scored by `ResearchBench.score`.
extension LibraryModel {
    public func runResearchBench(_ fixture: ResearchBench.Fixture, notebook: String, progress: (@MainActor (Int, Int, String) -> Void)? = nil) async -> ResearchBench.Report {
        var pairs: [ResearchBench.Pair] = []
        let total = fixture.questions.count * 2
        var done = 0
        for q in fixture.questions {
            if Task.isCancelled { break }
            progress?(done, total, "Plain: \(q.question)")
            var problem: String?
            let old: ResearchBench.Side
            do {
                let a = try await localAnswer(question: q.question, notebook: notebook)
                old = .init(answer: a.answer, sources: Self.names(a.sources), score: ResearchBench.score(q, answer: a.answer, passages: a.sources.map(\.text), seconds: a.seconds))
            } catch {
                problem = "plain answer failed: \(error.localizedDescription)"
                old = .init(answer: "", sources: [], score: ResearchBench.score(q, answer: "", passages: [], seconds: 0))
            }
            done += 1
            if Task.isCancelled { break }
            progress?(done, total, "Deep: \(q.question)")
            let new: ResearchBench.Side
            do {
                let d = try await deepAnswer(question: q.question, notebook: notebook)
                new = .init(answer: d.answer, sources: Self.names(d.sources), score: ResearchBench.score(q, answer: d.answer, passages: d.sources.map(\.text), seconds: d.seconds))
            } catch {
                problem = (problem.map { $0 + "; " } ?? "") + "deep answer failed: \(error.localizedDescription)"
                new = .init(answer: "", sources: [], score: ResearchBench.score(q, answer: "", passages: [], seconds: 0))
            }
            done += 1
            pairs.append(.init(question: q, old: old, new: new, problem: problem))
            progress?(done, total, "")
        }
        return ResearchBench.Report(notebookTitle: notebookTitle(notebook), pairs: pairs)
    }

    private static func names(_ hits: [LibraryHit]) -> [String] {
        var out: [String] = []
        for h in hits where !out.contains(h.filename) { out.append(h.filename) }
        return out
    }
}
