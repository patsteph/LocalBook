import CoreGraphics
import Foundation
import Testing
@testable import LocalBookCore

/// The visuals engine's deterministic half: `VisualLayout` places a spec as a scene, `VisualLint` checks it and
/// `VisualSVG` writes it. These run with the real fonts, so a card that cannot hold its words fails here first.
@Suite("Visual scene")
struct VisualSceneTests {
    private func spec(_ json: String, _ layout: VisualSpec.Layout) throws -> VisualSpec {
        try #require(VisualSpec.parse(json, layout: layout))
    }

    private func texts(_ scene: VisualScene) -> [VisualTextBlock] {
        scene.nodes.compactMap { node -> VisualTextBlock? in if case .text(let t) = node { return t } else { return nil } }
    }

    @Test("words wrap inside their box and never past it")
    func wrapping() {
        let style = VisualTextStyle(size: 20)
        let (lines, lh, ascent) = VisualText.wrap("A reranker scores each candidate passage against the question and keeps the best few for the answer model", style: style, width: 300)
        #expect(lines.count >= 3)
        #expect(lh > 20 && ascent > 10)
        for line in lines { #expect(VisualText.width(of: line, style: style) <= 300, "\(line)") }
        #expect(lines.joined(separator: " ").contains("answer model"))
        #expect(VisualText.wrap("one\n\ntwo", style: style, width: 300).lines == ["one", "two"])
    }

    @Test("a flowchart of seven steps snakes over two rows, fits and passes the lint")
    func flowchart() throws {
        let steps = (1...7).map { #"{"title": "Step \#($0) with a name", "detail": "What happens in this step, in one sentence that wraps."}"# }
        let s = try spec(#"{"title": "How it works", "steps": [\#(steps.joined(separator: ","))]}"#, .flowchart)
        let scene = VisualLayout.scene(for: s)
        let cards = scene.nodes.filter { if case .card = $0 { true } else { false } }
        #expect(cards.count == 7)
        let arrows = scene.nodes.filter { if case .fill = $0 { true } else { false } }
        #expect(arrows.count == 6, "an arrow between each pair of steps, including the turn between rows")
        #expect(VisualLint.check(scene).isEmpty, "\(VisualLint.check(scene))")
        #expect(scene.scale == 1)
        let frame = CGRect(origin: .zero, size: scene.size)
        for r in scene.frames { #expect(frame.contains(r)) }
    }

    @Test("a deep mind map opened everywhere shrinks to fit instead of running off the slide")
    func mindmap() throws {
        let branches = (1...8).map { b in
            let children = (1...6).map { "\"Child \($0) of branch \(b) with a few more words\"" }.joined(separator: ",")
            return "{\"title\": \"Branch \(b) title\", \"children\": [\(children)]}"
        }
        let s = try spec(#"{"title": "Everything in the notebook", "branches": [\#(branches.joined(separator: ","))]}"#, .mindmap)
        let folded = VisualLayout.scene(for: s)
        #expect(VisualLint.check(folded).filter { $0.kind == .offSlide || $0.kind == .overlap }.isEmpty)
        #expect(texts(folded).contains { $0.lines.first == "+3 more" })
        let open = VisualLayout.scene(for: s, expanded: Set(0..<8))
        #expect(open.scale < 1)
        #expect(VisualLint.check(open).filter { $0.kind == .offSlide || $0.kind == .overlap }.isEmpty, "\(VisualLint.check(open))")
        let hits = open.nodes.compactMap { node -> Int? in if case .card(_, _, _, _, let h) = node { return h } else { return nil } }
        #expect(Set(hits) == Set(0..<8), "every branch capsule can be tapped")
    }

    @Test("a comparison, a timeline and an infographic at depth fit the frame")
    func others() throws {
        let rows = (1...10).map { #"{"label": "Criterion \#($0)", "cells": ["Option A does this well enough", "Option B is slower here", "Option C is not offered"]}"# }
        let c = try spec(#"{"title": "Alternatives", "columns": ["A", "B", "C"], "rows": [\#(rows.joined(separator: ","))]}"#, .comparison)
        let events = (1...12).map { #"{"when": "Month \#($0)", "title": "Event \#($0)", "detail": "A sentence about what changed and why it mattered."}"# }
        let t = try spec(#"{"title": "History", "events": [\#(events.joined(separator: ","))]}"#, .timeline)
        let i = try spec(#"{"title": "What matters", "stats": [{"value": "42 %", "label": "share"}, {"value": "1,200", "label": "items"}, {"value": "3×", "label": "faster"}, {"value": "$4.5M", "label": "saved"}, {"value": "9", "label": "teams"}], "points": [{"title": "One", "detail": "First point in a sentence."}, {"title": "Two", "detail": "Second point."}, {"title": "Three", "detail": "Third point, longer, wrapping to a second line when needed."}]}"#, .infographic)
        for s in [c, t, i] {
            let scene = VisualLayout.scene(for: s)
            let bad = VisualLint.check(scene).filter { $0.kind == .offSlide || $0.kind == .overlap || $0.kind == .cut }
            #expect(bad.isEmpty, "\(s.layout): \(bad)")
            #expect(VisualLayout.scene(for: s) == scene, "the same spec always draws the same picture")
        }
    }

    @Test("every form in the catalogue draws a realistic fill inside the frame with no overlap")
    func catalogue() throws {
        let seq = (1...6).map { #"{"title": "Stage \#($0) of the work", "value": "\#($0 * 10) %", "detail": "What this stage does, said in one sentence that wraps once."}"# }.joined(separator: ",")
        let groups = (1...4).map { g in "{\"title\": \"Group \(g) name\", \"children\": [" + (1...3).map { "\"Yes \($0): a short phrase for group \(g)\"" }.joined(separator: ",") + "]}" }.joined(separator: ",")
        let two = #"{"title": "Pros", "children": ["Fast to set up", "Cheap to run for small teams", "Well documented"]}, {"title": "Cons", "children": ["Slower at scale", "Fewer integrations"]}"#
        let items = (1...8).map { #"{"title": "Item \#($0)", "x": \#($0 % 5 + 1), "y": \#(($0 * 2) % 5 + 1)}"# }.joined(separator: ",")
        for layout in VisualSpec.Layout.allCases {
            let json: String = switch layout.shape {
            case .sequence: #"{"title": "The subject", "items": [\#(seq)]}"#
            case .groups: layout == .prosCons || layout == .beforeAfter ? #"{"title": "The subject", "groups": [\#(two)]}"# : #"{"title": "The subject", "groups": [\#(groups)]}"#
            case .matrix: #"{"title": "The subject", "columns": ["A", "B"], "rows": [{"label": "Cost", "cells": ["low", "high"]}, {"label": "Speed", "cells": ["slow", "fast"]}]}"#
            case .quadrant: #"{"title": "The subject", "axes": ["Effort", "Impact"], "items": [\#(items)]}"#
            case .figures: #"{"title": "The subject", "stats": [{"value": "42 %", "label": "share"}, {"value": "1,200", "label": "items"}, {"value": "3×", "label": "faster"}], "points": [{"title": "One", "detail": "First point."}, {"title": "Two", "detail": "Second point."}]}"#
            }
            let s = try spec(json, layout)
            #expect(s.layout == layout)
            let scene = VisualLayout.scene(for: s)
            let bad = VisualLint.check(scene).filter { $0.kind == .offSlide || $0.kind == .overlap || $0.kind == .cut || $0.kind == .empty }
            #expect(bad.isEmpty, "\(layout): \(bad)")
            #expect(scene.scale >= 0.7, "\(layout) had to shrink to \(scene.scale)")
            #expect(texts(scene).count >= 3, "\(layout) says too little")
            for other in layout.alternatives {
                #expect(other.shape == layout.shape)
                #expect(!VisualLayout.scene(for: s.drawn(as: other)).nodes.isEmpty, "\(layout) drawn as \(other)")
            }
        }
    }

    @Test("a decision tree labels its branches and a quadrant places every item")
    func decisionsAndQuadrant() throws {
        let d = try spec(#"{"title": "Ship it?", "groups": [{"title": "Do the tests pass?", "children": ["Yes: ship it", "No: fix first"]}, {"title": "Is it Friday?", "children": ["Yes: wait for Monday", "No: deploy now"]}]}"#, .decisionTree)
        let ds = VisualLayout.scene(for: d)
        let words = texts(ds).flatMap(\.lines)
        #expect(words.contains("YES") && words.contains("NO") && words.contains("ship it"))
        let q = try spec(#"{"title": "Where to spend", "axes": ["Effort", "Impact"], "items": [{"title": "Search", "x": 1, "y": 5}, {"title": "Themes", "x": 5, "y": 1}]}"#, .quadrant)
        let qs = VisualLayout.scene(for: q)
        let dots = qs.nodes.filter { if case .dot = $0 { true } else { false } }
        #expect(dots.count == 2)
        #expect(texts(qs).flatMap(\.lines).contains { $0.contains("Effort") })
    }

    @Test("a quadrant reads scores written as level words under the axes' own names, and names unnamed axes")
    func quadrantAliases() throws {
        let q = try spec(#"{"title": "Techniques", "axes": ["Effort", "Impact"], "techniques": [{"technique": "RAG", "effort": "Low", "impact": "High"}, {"technique": "Pretraining", "effort": "Very high", "impact": 5}]}"#, .quadrant)
        #expect(q.items.map(\.title) == ["RAG", "Pretraining"] || q.items.map(\.title) == ["Pretraining", "RAG"])
        let rag = try #require(q.items.first { $0.title == "RAG" })
        #expect(rag.value == "1.5,4.5")
        let bare = try spec(#"{"title": "T", "items": [{"title": "A", "cost": 2, "value": 4}, {"title": "B", "cost": 5, "value": 1}]}"#, .quadrant)
        #expect(bare.columns == ["Cost", "Value"] && bare.items.count == 2)
    }

    @Test("ticks and crosses dressed as a decision tree are drawn as the comparison table they are, never a mind map")
    func decisionsNeedAdvice() throws {
        let matrix = #"{"title": "Guide", "groups": [{"title": "Knowledge update need:", "children": ["RAG: ✓", "Fine-tuning: ✗", "Long context: ✗"]}, {"title": "Citations needed:", "children": ["RAG: ✓", "Fine-tuning: ✗"]}]}"#
        #expect(VisualSpec.parse(matrix, layout: .decisionTree) == nil)
        let table = try #require(VisualSpec.parseAnyShape(matrix, preferring: .decisionTree))
        #expect(table.layout == .comparison)
        #expect(table.columns == ["RAG", "Fine-tuning", "Long context"])
        #expect(table.rows.map(\.label) == ["Knowledge update need", "Citations needed"])
        #expect(table.rows[1].cells == ["✓", "✗", ""])
        // Questions with no outcomes at all are not a mind map of bare questions either: the engine asks again.
        let bare = #"{"title": "Guide", "questions": [{"question": "Does the data change?"}, {"question": "Need citations?"}]}"#
        #expect(VisualSpec.parseAnyShape(bare, preferring: .decisionTree) == nil)
        #expect(VisualSpec.request(.decisionTree, about: "x").contains("\"questions\""))
    }

    @Test("a decision guide reads question/yes/no entries, yes/no objects and outcome objects as Yes: and No: outcomes")
    func decisionShapes() throws {
        let natural = #"{"title": "Fine-tune or retrieve", "questions": [{"question": "Does the knowledge change weekly?", "yes": "Use retrieval", "no": "Ask the next question"}, {"question": "Do you need a new style or format?", "yes": "Fine-tune", "no": "Use retrieval"}]}"#
        let t = try spec(natural, .decisionTree)
        #expect(t.layout == .decisionTree && t.items.count == 2)
        #expect(t.items[0].title == "Does the knowledge change weekly?")
        #expect(t.items[0].children == ["Yes: Use retrieval", "No: Ask the next question"])
        let nested = #"{"title": "G", "groups": [{"title": "Is the data private?", "yes": {"advice": "Run it locally"}, "no": {"advice": "Either works"}}, {"title": "Is latency critical?", "children": [{"answer": "Yes", "then": "Smaller model"}, {"answer": "No", "then": "Larger model"}]}]}"#
        let n = try spec(nested, .decisionTree)
        #expect(n.items[0].children == ["Yes: Run it locally", "No: Either works"])
        #expect(n.items[1].children == ["Yes: Smaller model", "No: Larger model"])
        let scene = VisualLayout.scene(for: t)
        #expect(VisualLint.check(scene).filter { $0.kind == .cut || $0.kind == .offSlide || $0.kind == .overlap }.isEmpty)
        // Drawn as a flow: a diamond per question, "Use retrieval" on a pill, YES and NO on the arrows, nothing past the edge.
        let words = scene.nodes.compactMap { n -> [String]? in if case .text(let t) = n { return t.lines } else { return nil } }.flatMap { $0 }
        #expect(words.contains("YES") && words.contains("NO") && words.contains("Use retrieval"))
        #expect(scene.nodes.filter { if case .fill(let pts, _) = $0 { return pts.count == 4 } else { return false } }.count == 2)
        #expect(Builder.continues("Ask the next question") && Builder.continues("") && !Builder.continues("Use retrieval"))
        // Six questions still fit, shrunk if they must, with no pill off the slide.
        let six = try spec(#"{"title": "Long guide", "questions": [{"question": "Does the knowledge change every week or faster?", "yes": "Use retrieval with a fresh index", "no": "Ask the next question"}, {"question": "Do you need citations back to the source documents?", "yes": "Use retrieval", "no": "Ask the next question"}, {"question": "Is the corpus larger than the context window?", "yes": "Use retrieval", "no": "Ask the next question"}, {"question": "Do you need a new tone, format or persona?", "yes": "Fine-tune a small model", "no": "Ask the next question"}, {"question": "Is latency critical?", "yes": "Long context with caching", "no": "Ask the next question"}, {"question": "Is the data private?", "yes": "Run everything locally", "no": "Either route works"}]}"#, .decisionTree)
        #expect(VisualLint.check(VisualLayout.scene(for: six)).filter { $0.kind == .cut || $0.kind == .offSlide || $0.kind == .overlap }.isEmpty)
    }

    @Test("two axes place items by their cell in words, by grouped cells, by a cell dictionary, and read a name beside a rationale")
    func quadrantCells() throws {
        let worded = try spec(#"{"title": "T", "axes": ["Effort", "Impact"], "items": [{"title": "RAG", "quadrant": "Low effort, high impact"}, {"title": "Pretraining", "quadrant": "High effort, low impact"}]}"#, .quadrant)
        #expect(worded.items.first { $0.title == "RAG" }?.value == "1.5,4.5")
        #expect(worded.items.first { $0.title == "Pretraining" }?.value == "4.5,1.5")
        let grouped = try spec(#"{"title": "T", "axes": ["Effort", "Impact"], "quadrants": [{"title": "Quick wins", "description": "low effort, high impact", "items": ["RAG", "Prompting"]}, {"title": "Big bets", "description": "high effort, high impact", "items": ["Pretraining"]}]}"#, .quadrant)
        #expect(grouped.items.count == 3)
        // Two names in one cell spread apart inside it, still low effort and high impact.
        let rag = try #require(grouped.items.first { $0.title == "RAG" }), prompting = try #require(grouped.items.first { $0.title == "Prompting" })
        #expect(rag.value != prompting.value)
        for v in [rag.value, prompting.value] {
            let p = v.split(separator: ",").compactMap { Double($0) }
            #expect(p.count == 2 && p[0] < 3 && p[1] > 3)
        }
        // The schema the model is asked for: four named cells, each with its names.
        let asked = try spec(#"{"title": "Techniques", "axes": ["Effort", "Impact"], "cells": [{"cell": "low effort, low impact", "items": ["Prompting"]}, {"cell": "high effort, low impact", "items": ["Pretraining"]}, {"cell": "low effort, high impact", "items": ["RAG", "Few-shot"]}, {"cell": "high effort, high impact", "items": ["Fine-tuning"]}]}"#, .quadrant)
        #expect(asked.items.count == 5 && asked.columns == ["Effort", "Impact"])
        let pre = try #require(asked.items.first { $0.title == "Pretraining" }).value.split(separator: ",").compactMap { Double($0) }
        #expect(pre[0] > 3 && pre[1] < 3)
        #expect(VisualSpec.request(.quadrant, about: "x").contains("\"cells\""))
        // Cells that carry their own label and object members: the members are the items, never the cell's label.
        let labelled = try spec(#"{"title": "T", "axes": ["Scope", "Source"], "cells": [{"cell": "low effort, high impact", "title": "Adaptive Generalists", "items": [{"name": "RAG"}, {"name": "Prompting"}]}, {"cell": "high effort, high impact", "title": "Cognitive Mirrors", "items": [{"name": "Fine-tuning"}]}]}"#, .quadrant)
        #expect(labelled.items.map(\.title).sorted() == ["Fine-tuning", "Prompting", "RAG"])
        // The ask names the axes: they are read, put in the request, and the drawn cells are captioned with them.
        #expect(VisualPick.axes(in: "Plot the main AI techniques on two axes, effort against impact") == ["Effort", "Impact"])
        #expect(VisualPick.axes(in: "A 2x2 of urgency and importance for the tasks") == ["Urgency", "Importance"])
        #expect(VisualPick.axes(in: "Rank the top five risks") == nil)
        #expect(VisualSpec.request(.quadrant, about: "x", axes: ["Effort", "Impact"]).contains("Effort (horizontal) and Impact (vertical)"))
        let captions = VisualLayout.scene(for: asked).nodes.compactMap { n -> String? in if case .text(let t) = n { return t.lines.joined() } else { return nil } }
        #expect(captions.contains("Low Effort · High Impact") && captions.contains("High Effort · Low Impact"))
        let scene = VisualLayout.scene(for: asked)
        #expect(VisualLint.check(scene).filter { $0.kind == .cut || $0.kind == .offSlide || $0.kind == .overlap }.isEmpty)
        let dict = try spec(#"{"title": "T", "axes": ["Effort", "Impact"], "quadrants": {"High effort / Low impact": ["Pretraining"], "Low effort / High impact": ["RAG"]}}"#, .quadrant)
        #expect(dict.items.count == 2 && dict.items.first { $0.title == "RAG" }?.value == "1.5,4.5")
        let reasoned = try spec(#"{"title": "T", "axes": ["Effort", "Impact"], "items": [{"technique": "RAG", "effort": "Low", "impact": "High", "rationale": "Needs only an index of the documents and a retriever in front of the model"}]}"#, .quadrant)
        #expect(reasoned.items.map(\.title) == ["RAG"])
    }

    @Test("the real replies of 2026-11-24: an empty skeleton is seen as empty, the flat retry draws, and the ask's subject is read without its form words")
    func realReplies() throws {
        // What the model sent twice for statement 5: the four cells, all empty. Not drawable, and recognised as the skeleton.
        let skeleton = #"```json {   "title": "AI Research Techniques Map",   "axes": [     "Effort",     "Impact"   ],   "cells": [     {       "cell": "low effort, low impact",       "items": []     },     {       "cell": "high effort, low impact",       "items": []     },     {       "cell": "low effort, high impact",       "items": []     },     {       "cell": "high effort, high impact",       "items": []     }   ] } ```"#
        #expect(VisualSpec.parseAnyShape(skeleton, preferring: .quadrant) == nil)
        #expect(VisualSpec.listsEmpty(skeleton))
        #expect(!VisualSpec.listsEmpty(#"{"title": "T", "axes": ["A", "B"], "cells": [{"cell": "low a, low b", "items": ["x"]}]}"#))
        // The cells filled with years, not levels: nothing placed, nothing invented.
        let years = #"{"title": "AI Index Report 2026", "axes": ["Year", "Earliest grade"], "cells": [{"cell": "2025 - DRAFT", "items": ["9–12 elective"]}, {"cell": "2024", "items": ["Kindergarten"]}]}"#
        #expect(VisualSpec.parse(years, layout: .quadrant) == nil)
        // The second ask's flat form, at the top level or under a key, with the scores as numbers or words.
        let flat = try spec(#"{"RAG": [2, 5], "Fine-tuning": [4, 4], "Prompting": ["low", "medium"]}"#, .quadrant)
        #expect(flat.items.map(\.title) == ["Fine-tuning", "Prompting", "RAG"])
        #expect(flat.items.first { $0.title == "RAG" }?.value == "2.0,5.0" || flat.items.first { $0.title == "RAG" }?.value == "2,5")
        let keyed = try spec(#"{"title": "Map", "axes": ["Effort", "Impact"], "scores": {"RAG": [2, 5], "Fine-tuning": [4, 4]}}"#, .quadrant)
        #expect(keyed.items.count == 2 && keyed.columns == ["Effort", "Impact"])
        let retry = VisualSpec.retryRequest(.quadrant, about: "x", axes: ["Effort", "Impact"], emptyLists: true)
        #expect(retry.contains("[Effort score, Impact score]") && retry.contains("left every list empty"))
        // The subject the notebook is searched for: the form words are gone, the matter stays.
        #expect(VisualPick.subject(of: "Plot the main AI techniques on two axes, effort against impact") == "main AI techniques")
        #expect(VisualPick.subject(of: "Whether to fine-tune a model or use retrieval: a decision guide") == "Whether to fine-tune a model or use retrieval")
        #expect(VisualPick.subject(of: "AI agents at a glance: what matters and why") == "AI agents")
        #expect(VisualPick.subject(of: "The value proposition of running AI models locally instead of in the cloud") == "running AI models locally instead of in the cloud")
        #expect(VisualPick.subject(of: "The feedback loop of training, evaluation and fine-tuning in model development") == "training, evaluation and fine-tuning in model development")
        #expect(VisualPick.subject(of: "Rank the top five risks of AI agents in order of importance") == "risks of AI agents")
        #expect(VisualPick.subject(of: "Transformers") == "Transformers")
    }

    @Test("the real replies of 2026-11-25: two rows or two branches are seen as thin, a full table is not, and a short table still reaches the foot of the slide")
    func thinReplies() throws {
        // 09-compare-deep as the phone of the golden set drew it: two rows, two columns.
        let two = try spec(#"{"title":"AI Research Alternatives Comparison","columns":["Alternative","Focus/Advantage"],"rows":[{"cells":["open-source option","deep customization of \"judge\" prompts"],"label":"grouse"},{"cells":["aggregated view","high-level picture of system's performance"],"label":"deceasedval"}]}"#, .comparison)
        #expect(VisualSpec.thinness(two, detail: .deep)?.contains("only 2 rows") == true)
        #expect(VisualSpec.thinness(two, detail: .overview)?.contains("only 2 rows") == true)
        let rows = (1...4).map { #"{"label": "Criterion \#($0)", "cells": ["Option A does this well", "Option B is slower here"]}"# }
        let four = try spec(#"{"title": "Alternatives", "columns": ["A", "B"], "rows": [\#(rows.joined(separator: ","))]}"#, .comparison)
        #expect(VisualSpec.thinness(four, detail: .overview) == nil)
        #expect(VisualSpec.thinness(four, detail: .deep) != nil)
        #expect(VisualSpec.weight(four) > VisualSpec.weight(two))
        // 01-mindmap-overview: two branches of two points.
        let map = try spec(#"{"title": "AI Research Notebook Mind Map", "groups": [{"title": "Key Points", "children": ["Hardware innovations", "Enterprise adoption accelerates"]}, {"title": "Technical Breakthroughs", "children": ["Advanced reasoning capabilities", "Native image generation"]}]}"#, .mindmap)
        #expect(VisualSpec.thinness(map, detail: .overview)?.contains("only 2 branches") == true)
        // A short table fills the slide: its last row ends in the lower third, with nothing cut or overlapping.
        let scene = VisualLayout.scene(for: four)
        let bad = VisualLint.check(scene).filter { $0.kind == .offSlide || $0.kind == .overlap || $0.kind == .cut }
        #expect(bad.isEmpty, "\(bad)")
        let lowest = scene.nodes.compactMap { node -> CGFloat? in if case .card(let r, _, _, _, _) = node { return r.maxY } else { return nil } }.max() ?? 0
        #expect(lowest > scene.size.height * 0.7, "the table ends at \(lowest) of \(scene.size.height)")
    }

    @Test("a reply with a trailing comma, a comment, or cut off by the token budget still draws what was complete")
    func repairedJSON() throws {
        let trailing = #"```json {"title": "T", "axes": ["Effort", "Impact"], "items": [{"title": "RAG", "x": 1, "y": 5}, {"title": "Fine-tuning", "x": 4, "y": 4},],} ```"#
        #expect(try spec(trailing, .quadrant).items.count == 2)
        let cut = #"{"title": "T", "axes": ["Effort", "Impact"], "items": [{"title": "RAG", "x": 1, "y": 5}, {"title": "Fine-tuning", "x": 4, "y": 4}, {"title": "Pretrai"#
        let q = try spec(cut, .quadrant)
        #expect(q.items.map(\.title) == ["RAG", "Fine-tuning"] && q.columns == ["Effort", "Impact"])
        let commented = "{\n  // the map\n  \"title\": \"T\",\n  \"groups\": [{\"title\": \"A\", \"children\": [\"a\", \"b\"]}]\n}"
        #expect(try spec(commented, .mindmap).items.count == 1)
        #expect(JSONObjects.first(in: "Sorry, I cannot draw that.") == nil)
    }

    @Test("the SVG names every line, escapes markup and carries the theme's colours")
    func svg() throws {
        let s = try spec(#"{"title": "Cats & dogs", "steps": [{"title": "<Feed>", "detail": "twice a day"}]}"#, .flowchart)
        let scene = VisualLayout.scene(for: s)
        let svg = VisualSVG.render(scene)
        #expect(svg.hasPrefix("<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 1600 900'"))
        #expect(svg.hasSuffix("</svg>"))
        #expect(svg.contains("<title>Cats &amp; dogs</title>"))
        #expect(svg.contains(">&lt;Feed&gt;</text>"))
        let lines = texts(scene).map(\.lines.count).reduce(0, +)
        #expect(svg.components(separatedBy: "<text ").count - 1 == lines)
        #expect(svg.contains("fill='\(VisualTheme.clean.light.accents[0].hex)'"))
        #expect(VisualSVG.render(scene, dark: true).contains("fill='\(VisualTheme.clean.dark.background.hex)'"))
    }

    @Test("the lint sees a card past the edge, an overlap and an empty slide")
    func lint() {
        var scene = VisualScene()
        #expect(VisualLint.check(scene).map(\.kind) == [.empty])
        scene.add(.card(CGRect(x: 1500, y: 100, width: 200, height: 100), fill: .surface, stroke: nil, radius: 8, hit: nil))
        scene.add(.card(CGRect(x: 100, y: 100, width: 200, height: 100), fill: .surface, stroke: nil, radius: 8, hit: nil))
        scene.add(.card(CGRect(x: 200, y: 150, width: 200, height: 100), fill: .surface, stroke: nil, radius: 8, hit: nil))
        scene.add(.text(VisualTextBlock(frame: CGRect(x: 100, y: 400, width: 200, height: 24), lines: ["words"], style: .init(size: 20), lineHeight: 24, ascent: 18, truncated: false)))
        let kinds = VisualLint.check(scene).map(\.kind)
        #expect(kinds.contains(.offSlide) && kinds.contains(.overlap) && !kinds.contains(.empty))
    }

    @Test("every theme answers every role in both appearances and reads at WCAG contrast")
    func theme() {
        #expect(VisualTheme.all.count == 6 && Set(VisualTheme.all.map(\.id)).count == 6)
        #expect(VisualTheme.painted.map(\.id) == ["sketch", "whiteboard", "photo"])
        for theme in VisualTheme.all {
            for dark in [false, true] {
                for role in [VisualRole.ink, .quiet, .surface, .rule, .background, .onAccent, .scrim, .onImage, .accent(0), .accent(7), .tint(-1)] {
                    let c = theme.color(role, dark: dark)
                    #expect(c.r >= 0 && c.r <= 1 && c.a > 0 && c.a <= 1)
                }
            }
            #expect(theme.color(.tint(2), dark: false).a < 1)
            #expect(theme.contrastProblems().isEmpty, "\(theme.contrastProblems())")
            for icon in VisualIcon.allCases { #expect(!theme.symbol(for: icon).isEmpty) }
        }
        #expect(VisualTheme.RGB(0x2f6fed).hex == "#2f6fed")
        #expect(VisualTheme.RGB.contrast(VisualTheme.RGB(0xffffff), VisualTheme.RGB(0x000000)) > 20)
        #expect(VisualTheme.named("deck").id == "deck" && VisualTheme.named(nil) == .clean && VisualTheme.named("neon") == .clean)
    }

    @Test("a theme changes the face, the corners and the SVG, and the picture still fits")
    func themed() throws {
        let steps = (1...5).map { #"{"title": "Step \#($0)", "detail": "What happens in step \#($0), in one sentence."}"# }
        let s = try spec(#"{"title": "How it works", "items": [\#(steps.joined(separator: ","))]}"#, .flowchart)
        let plain = VisualLayout.scene(for: s)
        for theme in VisualTheme.all {
            let dressed = s.dressed(in: theme)
            #expect(dressed.theme == theme.id)
            let scene = VisualLayout.scene(for: dressed)
            #expect(VisualLint.check(scene).filter { $0.kind != .tiny }.isEmpty, "\(theme.id): \(VisualLint.check(scene))")
            #expect(texts(scene).allSatisfy { $0.style.design == theme.design }, Comment(rawValue: theme.id))
            let svg = VisualSlide.svg(for: dressed)
            #expect(svg.contains(theme.svgFontFamily) && svg.contains("fill='\(theme.light.background.hex)'"))
            if theme.heavyHeadings { #expect(texts(scene).contains { $0.style.weight == .heavy }) }
            if theme.outlinedCards { #expect(svg.contains("stroke='\(theme.light.ink.hex)'"), "tinted cards get an ink outline") }
        }
        #expect(VisualLayout.scene(for: s.dressed(in: .editorial)) != plain, "a serif measures differently")
        let data = try JSONEncoder().encode(s.dressed(in: .deck))
        let back = try JSONDecoder().decode(VisualSpec.self, from: data)
        #expect(back.theme == "deck")
        let old = try JSONDecoder().decode(VisualSpec.self, from: Data(#"{"layout": "mindmap", "title": "old"}"#.utf8))
        #expect(old.theme == nil && old.layout == .mindmap, "items saved before themes still open")
    }

    @Test("a backdrop takes the band's place under white words, the SVG puts the picture inline, and the forms without one are unchanged")
    func hero() throws {
        let offer = #"{"title": "One engine for every picture", "items": [{"title": "Faster", "children": ["No Python at runtime"]}, {"title": "Richer", "children": ["Seventeen forms", "Four themes"]}]}"#
        let plain = try spec(offer, .valueProposition)
        var painted = plain; painted.hero = "test-hero.png"
        let band = VisualLayout.scene(for: plain), picture = VisualLayout.scene(for: painted)
        #expect(!band.nodes.contains { if case .image = $0 { true } else { false } })
        #expect(picture.nodes.contains { if case .image = $0 { true } else { false } })
        #expect(picture.nodes.contains { if case .card(_, let fill, _, _, _) = $0, fill == .scrim { true } else { false } })
        #expect(texts(picture).contains { $0.style.role == .onImage } && !texts(band).contains { $0.style.role == .onImage })
        #expect(VisualLint.check(picture).filter { $0.kind != .tiny }.isEmpty, "\(VisualLint.check(picture))")
        // The infographic writes its title on the picture instead of above it; a flowchart never asks for one.
        let facts = #"{"title": "By the numbers", "stats": [{"value": "17", "label": "forms"}, {"value": "4", "label": "themes"}], "points": [{"title": "One engine", "detail": "The same scene on Mac and iPhone."}]}"#
        var info = try spec(facts, .infographic); info.hero = "x.png"
        let infoScene = VisualLayout.scene(for: info)
        #expect(infoScene.nodes.contains { if case .image = $0 { true } else { false } } && VisualLint.check(infoScene).filter { $0.kind != .tiny }.isEmpty)
        #expect(VisualHero.wants(.valueProposition) && VisualHero.wants(.infographic) && !VisualHero.wants(.flowchart))
        // No file on this device: the SVG draws the band; with the bytes, the picture goes inline and clipped.
        let fallback = VisualSVG.render(picture)
        #expect(!fallback.contains("<image") && fallback.contains("<rect"))
        let inline = VisualSVG.render(picture, hero: Data([0x89, 0x50, 0x4e, 0x47]))
        #expect(inline.contains("<image href='data:image/png;base64,iVBORw") && inline.contains("<clipPath id='hero1'"))
        // The prompt carries the title and forbids words; the seed is stable.
        let prompt = VisualHero.prompt(for: plain)
        #expect(prompt.contains("One engine for every picture") && prompt.lowercased().contains("no text") && prompt.contains("Faster"))
        #expect(VisualHero.seed(for: plain) == VisualHero.seed(for: painted) && VisualHero.seed(for: plain) != VisualHero.seed(for: info))
        #expect(VisualHero.width % 16 == 0 && VisualHero.height % 16 == 0)
        // Saved and read back; an item saved before backdrops has none.
        let data = try JSONEncoder().encode(painted)
        #expect(try JSONDecoder().decode(VisualSpec.self, from: data).hero == "test-hero.png")
        #expect(try JSONDecoder().decode(VisualSpec.self, from: Data(#"{"layout": "value_proposition", "title": "old"}"#.utf8)).hero == nil)
    }

    @Test("art direction follows the theme, the model's brief is cleaned, a painting lends its colours and the words stay legible")
    func artDirection() throws {
        let offer = #"{"title": "One engine", "items": [{"title": "Faster", "children": ["No Python"]}, {"title": "Richer", "children": ["Themes"]}]}"#
        var plain = try spec(offer, .valueProposition)
        #expect(VisualHero.prompt(for: plain).contains("flat vector") && VisualHero.prompt(for: plain).contains("No text"))
        plain.theme = "sketch"
        #expect(VisualHero.prompt(for: plain).contains("pencil"))
        let brief = VisualHero.enrichment(for: plain)
        #expect(brief.prompt.contains("One engine") && brief.prompt.contains("Faster") && brief.instructions.contains("60 words"))
        let cleaned = try #require(VisualHero.enriched("```\n“A lone lighthouse of stacked gears on a calm sea at dawn, warm light on brass.”\n\nSecond paragraph.", for: plain))
        #expect(cleaned.hasPrefix("A lone lighthouse") && !cleaned.contains("Second") && cleaned.contains("pencil") && cleaned.contains("No text"))
        #expect(VisualHero.enriched("ok", for: plain) == nil)
        #expect(VisualHero.refinePrompt(for: plain).contains("Keep the composition"))

        // A picture of two colours and a grey band gives those two colours, grey left out.
        let w = 128, h = 72
        let ctx = try #require(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 72))
        ctx.setFillColor(CGColor(red: 0.9, green: 0.5, blue: 0.1, alpha: 1)); ctx.fill(CGRect(x: 64, y: 0, width: 40, height: 72))
        ctx.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)); ctx.fill(CGRect(x: 104, y: 0, width: 24, height: 72))
        let picture = try #require(ctx.makeImage())
        let palette = VisualHero.palette(from: picture)
        #expect(palette.count == 2, "\(palette)")
        #expect(VisualTheme.RGB(hex: palette[0]).map { $0.b > $0.r } == true)       // the blue half first: it covers more
        // The theme takes them as its first accents, pushed until white words read on them; the rest is untouched.
        plain.palette = palette
        let dressed = plain.dressing
        #expect(dressed.light.accents[2] == VisualTheme.sketch.light.accents[2])
        for set in [dressed.light, dressed.dark] {
            for a in set.accents.prefix(2) { #expect(VisualTheme.RGB.contrast(a, set.onAccent) >= 3) }
        }
        #expect(VisualTheme.sketch.matched(to: ["#zz"]) == VisualTheme.sketch && VisualTheme.sketch.matched(to: nil) == VisualTheme.sketch)
        var one = plain; one.palette = ["#ff0000"]
        #expect(one.dressing == VisualTheme.sketch)
    }

    @Test("the hand-drawn themes waver every outline and line, paint the page behind every form, and still fit")
    func styles() throws {
        let steps = (1...6).map { #"{"title": "Step \#($0)", "detail": "What happens in step \#($0), in one sentence.", "children": ["If it fails, back to step 1", "Else carry on"]}"# }
        let s = try spec(#"{"title": "How it works", "lead": "Six steps from a raw file to an answer, with the loop that catches a bad read.", "items": [\#(steps.joined(separator: ","))]}"#, .flowchart)
        #expect(s.lead.hasPrefix("Six steps") && s.items[0].children.count == 2)
        for theme in [VisualTheme.whiteboard, .sketch] {
            let scene = VisualLayout.scene(for: s.dressed(in: theme))
            // Cards keep their frames (the lint sees the same picture) and no card carries a renderer outline.
            #expect(scene.nodes.contains { if case .card(_, _, let stroke, _, _) = $0 { stroke == nil } else { false } })
            #expect(!scene.nodes.contains { if case .card(_, _, let stroke, _, _) = $0 { stroke != nil } else { false } })
            // Every card has a wavering outline: a stroke of many short segments.
            let outlines = scene.nodes.filter { if case .stroke(let segs, _, _, _) = $0 { segs.count > 20 } else { false } }
            #expect(outlines.count >= 6, "\(theme.id): \(outlines.count)")
            #expect(VisualLint.check(scene).filter { $0.kind != .tiny }.isEmpty, "\(theme.id): \(VisualLint.check(scene))")
            #expect(VisualLayout.scene(for: s.dressed(in: theme)) == scene, "the waver is deterministic")
            #expect(texts(scene).contains { $0.lines.first?.hasPrefix("Six steps") == true }, "the lead line is drawn")
            #expect(texts(scene).contains { $0.lines.first?.hasPrefix("– If it fails") == true }, "sub-steps are drawn")
        }
        // The Clean picture has no waver and no ground.
        let clean = VisualLayout.scene(for: s)
        #expect(!clean.nodes.contains { if case .stroke(let segs, _, _, _) = $0 { segs.count > 20 } else { false } })
        #expect(!clean.nodes.contains { $0 == .ground })
        // A painted theme puts the ground first when the item has a picture, and never otherwise.
        for theme in VisualTheme.painted {
            var painted = s.dressed(in: theme); painted.hero = "x.png"
            let scene = VisualLayout.scene(for: painted)
            #expect(scene.nodes.first == .ground, Comment(rawValue: theme.id))
            #expect(!VisualLayout.scene(for: s.dressed(in: theme)).nodes.contains { $0 == .ground })
            #expect(VisualLint.check(scene).filter { $0.kind != .tiny }.isEmpty, "\(theme.id): \(VisualLint.check(scene))")
            let svg = VisualSVG.render(scene, theme: theme, hero: Data([0x89, 0x50, 0x4e, 0x47]))
            #expect(svg.contains("preserveAspectRatio='xMidYMid slice'/>") && svg.contains("fill-opacity"), Comment(rawValue: theme.id))
            #expect(!VisualSVG.render(scene, theme: theme).contains("<image"), "no file on this device: the background stands")
            #expect(VisualHero.wants(painted) && VisualHero.wants(s.dressed(in: theme)), "every form is painted in \(theme.id)")
        }
        #expect(!VisualHero.wants(s) && VisualHero.wants(s.drawn(as: .infographic)))
        // The whiteboard is painted from the theme's own sentence, not the subject; the others paint the subject.
        let board = s.dressed(in: .whiteboard), photo = s.dressed(in: .photo), pencil = s.dressed(in: .sketch)
        #expect(!VisualHero.wantsScene(board) && VisualHero.wantsScene(photo) && VisualHero.wantsScene(pencil) && VisualHero.wantsScene(s))
        #expect(VisualHero.prompt(for: board).contains("whiteboard") && !VisualHero.prompt(for: board).contains("How it works"))
        #expect(VisualHero.prompt(for: photo).contains("A wide picture of How it works") && VisualHero.prompt(for: photo).contains("photograph"))
        #expect(VisualHero.prompt(for: pencil).contains("pencil") && VisualHero.prompt(for: pencil).contains("uncluttered"))
        #expect(VisualHero.refinePrompt(for: photo).contains("photograph") && VisualHero.refinePrompt(for: pencil).contains("drawing") && VisualHero.refinePrompt(for: s).contains("gradients"))
        #expect(VisualHero.enrichment(for: photo).instructions.contains("photographer") && VisualHero.enrichment(for: photo).prompt.contains("full-page"))
        // The infographic's band on a painted page is a title card in the theme's ink, not a scrim.
        var info = try spec(#"{"title": "By the numbers", "lead": "Three figures.", "stats": [{"value": "17", "label": "forms"}, {"value": "6", "label": "themes"}], "points": []}"#, .infographic).dressed(in: .photo)
        info.hero = "x.png"
        let infoScene = VisualLayout.scene(for: info)
        #expect(!infoScene.nodes.contains { if case .card(_, let fill, _, _, _) = $0 { fill == .scrim } else { false } })
        #expect(texts(infoScene).contains { $0.lines == ["Three figures."] && $0.style.role == .quiet })
        // The marker and hand faces measure and draw by name; the system designs have none.
        #expect(VisualText.namedFace(VisualTextStyle(size: 20, weight: .bold)) == nil)
        var marker = VisualTextStyle(size: 20, weight: .bold); marker.design = .marker
        var hand = VisualTextStyle(size: 20); hand.design = .hand
        #expect(VisualText.namedFace(marker) == "MarkerFelt-Wide" && VisualText.namedFace(hand) == "Noteworthy-Light")
        #expect(VisualText.wrap("Words on a whiteboard, written with a marker", style: marker, width: 200).lines.count >= 2)
    }
}
