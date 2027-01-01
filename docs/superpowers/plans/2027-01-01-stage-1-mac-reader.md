# Stage 1: Mac Reader Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Mac app that opens a hand-written sample topic and teaches it with native text, eight kinds of animated visual, and quizzes, so the user can judge the look and feel before any research engine exists.

**Architecture:** Lessons are JSON data. `LearningsCore` (no UI) decodes, checks, grades and records progress, and computes diagram layout. `LearningsUI` draws every block, visual and quiz in SwiftUI for Mac and iPhone. `app/` is a thin Mac app that joins them: sidebar, reader, keyboard, saved progress.

**Tech Stack:** Swift 6.4, SwiftUI, Swift Charts, CoreText, AVFoundation (narration), Swift Testing, XcodeGen 2.48. No third-party packages in this stage.

**Spec:** `docs/superpowers/specs/2027-01-01-learnings-design.md` (sections 4, 6, 8, 9 and stage 1 of section 10)

## Global Constraints

- All paths below are relative to `Apps/Learnings`.
- Mac app: macOS 27.0. Packages also compile for iOS 26.5. Bundle ID `io.github.krsubham48.learnings`, product name `Learnings`.
- Mac app is not sandboxed. Stage 1 signs to run locally (`CODE_SIGN_IDENTITY: "-"`, manual style).
- No network calls in this stage. Outside links open in the browser.
- Lessons are data only. Nothing in a lesson file is ever run as code or shown in a web view.
- A lesson takes at most 10 minutes; 3 to 6 quiz questions; done = read and best quiz score at least 80%, or marked done by hand.
- Every answer option has an explanation.
- One accent colour. Tone colours have the same meaning in every visual (Task 7). Colour is never the only signal.
- Light and dark mode, text size and Reduce Motion are respected.
- Don't show controls for later stages (Today, Review, search, labs, add topic).
- Commits are pushed to `git@github.com:krsubham48/Learnings.git` (the user asked for this on 2027-01-01). Repo-local git identity: name `krsubham48`, and the same GitHub no-reply email as `../Jarvis` (read it with `git -C ../Jarvis config user.email`). Never the user's real email.

## Review Focus

1. **Typing in a quiz answer:** Space and arrow keys must type and move the cursor, not play or step a visual. → Task 11
2. **Leaving a lesson while a visual is talking:** playback and speech stop at once. → Task 8
3. **One damaged lesson file, or one from a newer app version:** the rest of the topic still opens, and that lesson says what is wrong. → Task 4
4. **App killed while saving progress:** a half-written last line is skipped, earlier progress survives, and the next save works. → Task 5
5. **Very long unbroken text** (a 400-character command): it scrolls inside its own box and never widens the page. → Task 7

## File Structure

```
.gitignore  README.md
scripts/check.sh                 all checks, in parallel
scripts/run-mac.sh               build and open the app
Packages/LearningsCore/
  Sources/LearningsCore/
    Format/Topic.swift           topic, levels, modules, lesson list
    Format/Lesson.swift          lesson, sections, sources, review cards
    Format/Block.swift           reading blocks
    Format/Visual.swift          eight visual types and their steps
    Format/Question.swift        eight question types
    Visual/VisualState.swift     what is shown at step N
    Visual/TextMeasure.swift     CoreText sizes, shared sizes and gaps
    Visual/SceneLayout.swift     box-and-arrow layout
    Visual/VisualFit.swift       "does it fit at this width" check
    Check/LessonValidator.swift  every format rule
    Quiz/QuizSession.swift       grading, shuffling, score
    Library/TopicLibrary.swift   finds and loads topic folders
    Progress/Progress.swift      events, summary, file store
  Sources/SampleTopic/           bundled sample topic (JSON and image)
  Tests/LearningsCoreTests/
Packages/LearningsUI/
  Sources/LearningsUI/
    Theme.swift  InlineText.swift  CodeHighlighter.swift
    Blocks/BlockView.swift       one small view per block
    Visuals/VisualPlayerModel.swift  VisualPlayerView.swift  Narrator.swift
    Visuals/<Kind>View.swift     one file per visual type
    Quiz/QuizView.swift  Quiz/QuestionViews.swift
    LessonView.swift             the whole lesson page
  Tests/LearningsUITests/        rendering tests; PNGs go to build/snapshots
app/
  project.yml
  Mac/LearningsApp.swift  AppModel.swift  SidebarView.swift  ReaderView.swift
  MacUITests/MainPathTests.swift
```

---

### Task 1: Repo and lesson format

**Files:** Create `.gitignore`, `Packages/LearningsCore/Package.swift`, the five `Format/*.swift` files. Test: `Tests/LearningsCoreTests/FormatTests.swift`.

**Interfaces — produces** (all `public`, `Codable`, `Equatable`, `Sendable`; anything with an `id` is `Identifiable`):

```swift
// Topic.swift
struct Topic { formatVersion: Int; id, title, summary: String; levels: [Level] }
struct Level { id: LevelID; modules: [Module] }        // enum LevelID: basics, core, advanced, expert
struct Module { id, title: String; lessons: [LessonRef] }
struct LessonRef { id, title: String; minutes: Int; essential: Bool; dependsOn: [String] }

// Lesson.swift
struct Lesson { formatVersion: Int; id, point: String; outcomes: [String]
  why, how, example, pitfalls, deeper: [Block]; quiz: [Question]; cards: [ReviewCard]; sources: [Source] }
struct Source { id, title: String; url: URL; checked: String; version: String? }   // checked: "2027-01-01"
struct ReviewCard { id, front, back: String }
enum LessonFormat { static let current = 1 }

// Block.swift
struct Block { id: String; content: BlockContent }
enum BlockContent { heading(String), paragraph(String), callout(CalloutKind, String)
  code(CodeBlock), terminal([TerminalEntry]), table(TableBlock), steps([String])
  term(term: String, definition: String), image(ImageBlock), video(VideoLink), visual(Visual) }
enum CalloutKind: String { keyIdea, pitfall, inPractice, analogy }
struct CodeBlock { language, code: String; highlight: [Int]; caption: String? }    // 1-based lines
struct TerminalEntry { command: String; output: String? }
struct TableBlock { header: [String]; rows: [[String]] }
struct ImageBlock { file, alt, credit, licence: String; caption: String? }
struct VideoLink { url: URL; title, why: String; startMinute: Int? }

// Visual.swift
enum Tone: String { neutral, compute, network, storage, control, success, danger }
enum NodeIcon: String { person, laptop, server, container, image, database, file, folder, lock, key,
  shield, globe, gear, clock, bug, cloud, process, network }
struct Visual { title, alt: String; kind: VisualKind; steps: [VisualStep] }
struct VisualStep { caption: String; narration: String?; show, hide, highlight: [String]
  relabel: [Relabel]; moves: [Move] }
struct Relabel { id, label: String }
struct Move { edge: String; label: String?; reverse: Bool }
enum VisualKind { scene(SceneVisual), sequence(SequenceVisual), layers(LayersVisual), tree(TreeVisual)
  grid(GridVisual), timeline(TimelineVisual), chart(ChartVisual), codeWalk(CodeWalkVisual) }
struct SceneVisual { items: [SceneItem]; edges: [SceneEdge] }
struct SceneItem { id, label: String; detail: String?; icon: NodeIcon?; tone: Tone; rank: Int; children: [SceneItem] }
struct SceneEdge { id, from, to: String; label: String?; dashed: Bool }
struct SequenceVisual { participants: [Participant]; messages: [Message] }
struct Participant { id, label: String; tone: Tone }
struct Message { id, from, to, label: String; reply: Bool }
struct LayersVisual { mode: LayersMode; layers: [Layer] }      // stack: bottom first. wrap: outermost first
struct Layer { id, label: String; detail: String?; tone: Tone }
struct TreeVisual { root: TreeNode }
struct TreeNode { id, label: String; detail: String?; tone: Tone; children: [TreeNode] }
struct GridVisual { columns: Int; columnLabels, rowLabels: [String]; cells: [Cell] }
struct Cell { id, label: String; detail: String?; span: Int; tone: Tone }          // span defaults to 1
struct TimelineVisual { unit: String; end: Double; lanes: [Lane]; markers: [Marker] }
struct Lane { id, label: String; bars: [Bar] }
struct Bar { id, label: String; start, end: Double; tone: Tone }
struct Marker { id, label: String; at: Double }
struct ChartVisual { form: ChartForm; xLabel, yLabel: String; series: [Series]; rules: [Rule] } // line, area, bar
struct Series { id, label: String; tone: Tone; points: [Point] }
struct Point { x: Double; label: String?; y: Double }          // bar charts use label as the category
struct Rule { id, label: String; y: Double }
struct CodeWalkVisual { language, code: String; notes: [CodeNote] }
struct CodeNote { id: String; from, to: Int; text: String }

// Question.swift
struct Question { id, prompt, explanation: String; placement: Bool; body: QuestionBody }
struct Option { id, text, explanation: String; correct: Bool }
enum QuestionBody { single([Option]), multiple([Option]), order([OrderItem]), match([MatchPair])
  complete(template: String, accepted: [String]), predict(command: String, options: [Option])
  tapDiagram(visual: Visual, correct: [String], notes: [String: String])
  diagnose(evidence: [TerminalEntry], options: [Option]) }
struct OrderItem { id, text: String }                          // listed in the correct order
struct MatchPair { id, left, right: String }
```

**JSON rule:** every enum case becomes one flat object with a tag: `type` for blocks and questions, `kind` for visuals. Example: `{"id":"b1","type":"callout","kind":"pitfall","text":"…"}`, `{"id":"v1","type":"visual","visual":{"kind":"tree","title":"…","alt":"…","root":{…},"steps":[…]}}`. Structs inside a case (code, table, image, video, and each visual type) put their fields directly in that object; only `visual` is nested, as shown. Keys for unlabelled values: `text` for a single string, `entries` for terminal, `items` for steps and order, `options` for single and multiple, `pairs` for match. Labelled values use their label as the key. Missing arrays decode as `[]`, missing Bools as `false`, missing `tone` as `neutral`.

- [ ] **Step 1:** Run `git init -b main` in `Apps/Learnings`, set the repo-local identity from Global Constraints, and write `.gitignore` with: `.DS_Store`, `.build/`, `build/`, `app/*.xcodeproj`, `*.xcuserdata`, `.superpowers/`. Commit the spec and this plan.
- [ ] **Step 2:** Create the package: tools version 6.4, platforms `.macOS(.v27), .iOS("26.5")`, library and test target `LearningsCore`.
- [ ] **Step 3: Write the failing tests**

```swift
@Test func decodesFlatBlock() throws        // the callout example above
  #expect(block == Block(id: "b1", content: .callout(.pitfall, "…")))
@Test func decodesEveryVisualKind() throws  // one minimal JSON literal per kind, 8 cases
  #expect(visual.kind is the expected case); #expect(try roundTrip(visual) == visual)
@Test func decodesEveryQuestionType() throws // 8 cases, same two checks
@Test func missingFieldsGetDefaults() throws
  #expect(step.show == [] && step.moves == []); #expect(cell.span == 1); #expect(layer.tone == .neutral)
@Test func unknownBlockTypeNamesIt()
  // error description contains "unknown block type 'hologram'" and the block id
```

- [ ] **Step 4:** Run `swift test --package-path Packages/LearningsCore`. Expected: fails to compile, types missing.
- [ ] **Step 5:** Implement the types with hand-written `Codable` for the three tagged enums.
- [ ] **Step 6:** Run the same command. Expected: PASS.
- [ ] **Step 7:** Commit `feat: lesson format`.

---

### Task 2: What a visual shows at each step

**Files:** Create `Visual/VisualState.swift`. Test: `VisualStateTests.swift`.

**Interfaces — produces:**
```swift
public struct VisualState: Equatable, Sendable { visible, highlighted: Set<String>; labels: [String: String]; moves: [Move] }
public extension Visual { var elementIDs: [String]; var parents: [String: String]; func state(at index: Int) -> VisualState }
```

**Rules:** `show`, `hide` and `relabel` carry forward to later steps; `highlight` and `moves` belong to one step only. An element starts hidden only if the first step that lists it in `show` or `hide` lists it in `show`. An element counts as visible only if all its parents are, and an edge or message only if both its ends are. An index outside the range is clamped; with no steps, everything is visible.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func elementIsHiddenUntilFirstShown()   // step 1 shows "pod-b"; absent at 0, present at 1 and 2
@Test func highlightLastsOneStep()            // highlighted at 1, empty at 2
@Test func relabelCarriesForward()            // labels["rs"] == "3 of 3" at 1 and 2, nil at 0
@Test func hidingAGroupHidesChildrenAndEdges()
@Test func seekingBackGivesTheSameState()     // state(at: 1) equal before and after calling state(at: 3)
@Test func indexIsClamped()                   // state(at: 99) == state(at: last); state(at: -1) == state(at: 0)
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsCore --filter VisualState`. Expected: FAIL.
- [ ] **Step 3:** Implement as a pure fold over `steps[0...index]`.
- [ ] **Step 4:** Run again. Expected: PASS. Commit `feat: visual step state`.

---

### Task 3: Quiz grading

**Files:** Create `Quiz/QuizSession.swift`. Test: `QuizSessionTests.swift`.

**Interfaces — produces:**
```swift
public enum Answer: Equatable, Sendable { choice(String), choices(Set<String>), order([String]), match([String: String]), text(String), tapped(String) }
public struct Grade: Equatable, Sendable { correct: Bool; explanation: String; optionNotes: [String: String] }
public func grade(_ question: Question, _ answer: Answer) -> Grade
public struct QuizSession: Sendable {
  init(questions: [Question], seed: UInt64)
  var index: Int { get }; var isFinished: Bool { get }; var correctCount: Int { get }; var total: Int { get }
  func displayOrder(for questionID: String) -> [String]   // option or item ids as shown
  mutating func submit(_ answer: Answer) -> Grade; mutating func advance()
}
```

**Rules:** the first answer to each question counts. `match` maps left id to the chosen right id (a pair's right side uses the pair's id). `complete` trims ends, collapses runs of spaces and is case-sensitive. `tapDiagram` is correct for any id in `correct`. Display order is shuffled from the seed and stays fixed during the attempt; an `order` question is never shown already solved.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func multipleNeedsExactlyTheCorrectSet()      // missing one → false; one extra → false
@Test func completeIgnoresExtraSpacesNotCase()      // " docker   run nginx " ok; "Docker run nginx" not
@Test func gradeExplainsEveryOption()               // optionNotes has one entry per option
@Test func secondAnswerDoesNotChangeTheScore()
@Test func orderIsNeverShownSolved()                // seeds 0..<200, 3 items
@Test func sameSeedSameOrder()
@Test func wrongAnswerTypeIsIncorrectNotACrash()
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsCore --filter QuizSession`. Expected: FAIL.
- [ ] **Step 3:** Implement with a small seeded generator (SplitMix64).
- [ ] **Step 4:** Run again. Expected: PASS. Commit `feat: quiz grading`.

---

### Task 4: Format checks, topic library and gallery lessons

**Files:** Modify `Package.swift` (add library `SampleTopic` with its resources; the tests use it). Create `Check/LessonValidator.swift`, `Library/TopicLibrary.swift`, `Sources/SampleTopic/SampleTopic.swift`, `Sources/SampleTopic/Resources/sample/` (`topic.json`, `lessons/gallery-blocks.json`, `lessons/gallery-visuals.json`, `media/layers.png`). Test: `LessonValidatorTests.swift`, `TopicLibraryTests.swift`.

**Interfaces — produces:**
```swift
public struct ValidationIssue: Equatable, Sendable { path: String; message: String }  // path like "how[2].visual.steps[1]"
public enum LessonValidator { static func issues(in lesson: Lesson, ref: LessonRef, mediaFolder: URL?) -> [ValidationIssue]
                              static func issues(in topic: Topic) -> [ValidationIssue] }
public enum LessonState: Sendable { case ready(Lesson), missing, broken(String) }
public struct LoadedTopic: Identifiable, Sendable { topic: Topic; folder: URL; lessons: [String: LessonState] }
public struct TopicLibrary: Sendable { init(roots: [URL]); func load() -> [LoadedTopic] }
public enum SampleTopic { static var root: URL }   // folder that contains "sample"
```
A topic folder is `<root>/<topic id>/topic.json`, `lessons/<lesson id>.json`, `media/<file>`.

**Lesson rules** (each is one test case):

| Area | Rule |
|---|---|
| Ids | unique within a lesson; lesson id matches the ref; visual element ids unique within a visual |
| Shape | `how` has at least one visual; `why`, `example`, `pitfalls` not empty; at least 1 source; 1 to 4 outcomes |
| Length | point at most 30 words; paragraph at most 90; all text outside `deeper` at most 1,400 |
| Quiz | 3 to 6 questions; `single`, `predict`, `diagnose` have exactly 1 correct of at least 2; `multiple` has at least 1 correct and 1 wrong; `order` and `match` at least 3; `complete` has one `___` and at least 1 accepted answer; no empty explanation |
| Visual | 1 to 10 steps; caption at most 140 characters; every id in steps, edges, messages and `tapDiagram` exists; moves name an edge |
| Scene | at most 12 boxes without children; at most 3 levels deep; label at most 28 characters |
| Other visuals | cell spans add up to whole rows; bars have start < end ≤ timeline end; each series has at least 2 points; code notes stay within the code |
| Table | every row matches the header; at most 5 columns |
| Media | image file exists inside `media/` (no `/` or `..` in the name); credit and licence not empty; all links are https |

**Topic rules:** lesson ids unique; `dependsOn` names real lessons and has no cycles; minutes 1 to 10.

**Gallery content:** `gallery-blocks` (title "Every block") uses every reading block once, and question types single, multiple, order, match. `gallery-visuals` (title "Every visual") uses all eight visual types with at least 3 steps each, using the spec's examples (Service routing, TLS handshake, packet wrapping, filesystem, packet header, rolling update, CPU throttling, multi-stage Dockerfile), and question types complete, predict, tapDiagram, diagnose. `layers.png` is our own drawing: credit "Learnings", licence "Own work".

- [ ] **Step 1: Write the failing tests.** Table-driven: start from a valid lesson, break one thing per rule, expect exactly that path and a message naming the problem. Plus:

```swift
@Test func galleryLessonsHaveNoIssues()
@Test func galleryCoversEveryBlockVisualAndQuestionType()
@Test func damagedLessonDoesNotHideTheOthers()   // "{" in one file → .broken; the other is .ready
@Test func newerFormatSaysSo()                   // formatVersion 2 → .broken("This lesson needs a newer version of Learnings.")
@Test func unwrittenLessonIsMissing()            // in topic.json, no file → .missing
@Test func folderWithoutTopicFileIsSkipped()
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsCore --filter "Validator|Library"`. Expected: FAIL.
- [ ] **Step 3:** Implement the validator, one small function per table row.
- [ ] **Step 4:** Implement the library. Check `formatVersion` before decoding the rest. Two roots with the same topic id: the later root wins.
- [ ] **Step 5:** Write the gallery topic (level Basics, module "Gallery").
- [ ] **Step 6:** Run again. Expected: PASS. Commit `feat: format checks, library, gallery lessons`.

---

### Task 5: Progress

**Files:** Create `Progress/Progress.swift`. Test: `ProgressTests.swift`.

**Interfaces — produces:**
```swift
public struct LessonKey: Hashable, Codable, Sendable { topic, lesson: String }
public struct ProgressEvent: Codable, Equatable, Identifiable, Sendable { id: UUID; at: Date; device: String; lesson: LessonKey; action: Action
  enum Action: Codable, Equatable, Sendable { opened, read, quizFinished(correct: Int, total: Int), markedDone, markedNotDone } }
public enum LessonStatus: Sendable { notStarted, started, done }
public struct ProgressSummary: Sendable { init(events: [ProgressEvent]); func status(of: LessonKey) -> LessonStatus
  func bestScore(of: LessonKey) -> Double?; var lastOpened: LessonKey? }
public actor ProgressStore { init(file: URL); func load() throws -> [ProgressEvent]; func append(_ e: ProgressEvent) throws }
```

**Rules:** one JSON event per line, appended, never rewritten. Done = read and best score ≥ 0.8. The latest manual mark (by `at`, then `id`) wins over that rule, so reopening a lesson never undoes it. One exception: after `markedNotDone`, a later quiz score of at least 80% makes it done again. Duplicate event ids count once. Summaries don't depend on event order, which is what iCloud sync will need in stage 5.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func doneNeedsReadingAndEightyPercent()   // 4 of 5 + read → done; 3 of 4 + read → started; 5 of 5 unread → started
@Test func bestAttemptCounts()                  // 2/5 then 5/5 then 1/5 → bestScore 1.0
@Test func manualMarksWork()                    // markedDone → done; later markedNotDone → started
@Test func reopeningKeepsAManualMark()          // markedDone, then opened and read with no quiz → still done
@Test func passingAfterNotDoneCountsAgain()     // markedNotDone, then 5/5 → done
@Test func orderAndDuplicatesDontMatter()       // shuffled + doubled events give the same statuses
@Test func halfWrittenLastLineIsSkipped() async throws  // truncate file mid-line; load returns the earlier ones;
                                                        // append, load again → earlier ones plus the new one
@Test func missingFileMeansNoProgress() async throws
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsCore --filter Progress`. Expected: FAIL.
- [ ] **Step 3:** Implement. Before appending, if the file doesn't end in a newline, write one first.
- [ ] **Step 4:** Run again. Expected: PASS. Commit `feat: progress events`.

---

### Task 6: Diagram layout and fit check

**Files:** Create `Visual/TextMeasure.swift`, `Visual/SceneLayout.swift`, `Visual/VisualFit.swift`. Test: `SceneLayoutTests.swift`, `VisualFitTests.swift`.

**Interfaces — produces:**
```swift
public enum VisualText: Sendable { label, detail, edge }       // system 13 semibold, 11 regular, 11 medium
public func textSize(_ s: String, _ style: VisualText, scale: CGFloat, maxWidth: CGFloat) -> CGSize
public enum VisualMetrics { static let macWidth: CGFloat = 680, phoneWidth: CGFloat = 361   // plus the sizes below }
public struct SceneLayout: Equatable, Sendable { size: CGSize; frames: [String: CGRect]; edges: [EdgePath]
  static func make(_ scene: SceneVisual, width: CGFloat, scale: CGFloat) -> SceneLayout }
public struct EdgePath: Equatable, Sendable { id: String; points: [CGPoint]; labelFrame: CGRect?
  func point(at fraction: CGFloat) -> CGPoint }
public enum VisualFit { static func issues(_ visual: Visual, width: CGFloat, scale: CGFloat) -> [String] }
```

**Scene layout algorithm:**
1. Work from the inside out. In each container, children with the same `rank` form a band. Bands follow each other along the flow; items inside a band sit side by side across it, in file order.
2. A box is as wide as its text plus 24, between 88 and 160, and wraps to at most 2 lines. A group is its contents plus 12 padding and a 24-high title. Gaps: 16 within a band, 48 between bands.
3. Flow is left to right if `width` ≥ 560 and the result fits; otherwise top to bottom. Everything is centred across the flow.
4. An edge joins the facing sides of its two boxes: straight if they line up, otherwise an S-curve, stored as 25 points. Between items in the same band it joins their near sides. An edge pointing backwards goes around the outside of the bands.
5. Edge labels sit on the midpoint, on a background-coloured patch.

Frames are nested, so unrelated boxes can't overlap. Hidden elements keep their space, so nothing jumps between steps. Sizes are measured with every label an element ever has, including relabels.

**Fit check** reports: a scene wider than `width`; an edge passing through an unrelated box; an edge label covering a box; a label needing more than 2 lines; more than 4 sequence participants at phone width; a grid cell whose label doesn't fit; a tree label left with less than 120 points.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func bandsFollowTheFlow()             // client, service, pods at 680: x increases; at 361: y increases
@Test func childrenStayInsideTheirGroup()
@Test func siblingsNeverOverlap()           // 50 generated scenes, widths 361 and 680, scales 1 and 1.5
@Test func relabelDoesNotMoveAnything()     // layout is the same with and without playing steps
@Test func edgesStartAndEndOnBoxBorders()
@Test func edgeThroughAnotherBoxIsReported()   // ranks 0→2 with one box in rank 1 → one issue naming both
@Test func fourBoxesSideBySideAreTooWideForPhone()
@Test func galleryFitsBothScreens()         // every gallery visual: no issues at 361 and 680 at scale 1, and at 680 at scale 1.5
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsCore --filter "SceneLayout|VisualFit"`. Expected: FAIL.
- [ ] **Step 3:** Implement `textSize` with `CTFramesetterSuggestFrameSizeWithConstraints`. A trial on this Mac matched SwiftUI's own text sizes to within 1 point.
- [ ] **Step 4:** Implement `SceneLayout`, then `VisualFit`. If a gallery visual fails, fix the visual and not the rule.
- [ ] **Step 5:** Run again. Expected: PASS. Commit `feat: diagram layout`.

---

### Task 7: Look and reading blocks

**Files:** Create `Packages/LearningsUI/Package.swift`, `Theme.swift`, `InlineText.swift`, `CodeHighlighter.swift`, `Blocks/BlockView.swift`. Test: `Tests/LearningsUITests/Snapshot.swift`, `ThemeTests.swift`, `BlockTests.swift`.

**Interfaces — produces:**
```swift
public extension Tone { var color: Color; var meaning: String }
public extension NodeIcon { var symbol: String }
public extension EnvironmentValues { var readingScale: CGFloat }   // default 1
public struct InlineText: View { init(_ markdown: String) }
public struct BlockView: View { init(_ block: Block, mediaFolder: URL?) }
// tests only
@MainActor func snapshot(_ view: some View, _ name: String, width: CGFloat, scale: CGFloat = 1) throws -> [ColorScheme: CGSize]
```

**Colours** (light / dark). Boxes use the tone for the border and a 12% fill; text stays in the normal text colour.

| Tone | Means | Hex |
|---|---|---|
| neutral | people and anything else | 6B7280 / 9CA3AF |
| compute | things that run | 2563EB / 60A5FA |
| network | traffic, ports, services | 0E7490 / 22D3EE |
| storage | images, files, volumes | B45309 / FBBF24 |
| control | things that decide | A21CAF / E879F9 |
| success | allowed, healthy | 15803D / 4ADE80 |
| danger | blocked, failed, attack | DC2626 / F87171 |
| accent (app controls only) | | 4F46E5 / 818CF8 |

**Type and spacing:** body 15 with 6 line spacing, headings 20 semibold, lesson title 30 bold, code 13 monospaced, all times `readingScale`. Reading column 680 wide, 20 between blocks, corner radius 10.

**Blocks:** callouts have an icon and a title ("Key idea", "Watch out", "In practice", "Think of it like"). Code and terminal scroll sideways and have a Copy button that copies commands without prompts or output. Highlighting covers Dockerfile, shell, YAML and JSON; other languages are plain. Images show credit under the picture. Video links show title, why to watch, start minute and "Needs internet". Inline code is monospaced on a light patch.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func toneBordersAreVisible()          // contrast ≥ 3 against FFFFFF and 1E1E1E for every tone and accent
@Test func everyIconExists()                // NSImage(systemSymbolName:) is not nil for all NodeIcon cases
@Test func everyBlockRenders() throws       // each gallery block at 361 and 680, both schemes: width is exact, height > 0
@Test func longLineDoesNotWidenThePage() throws  // 400-character code line, terminal command and table cell at 361 → width 361
@Test func biggerTextMakesTallerBlocks() throws  // paragraph at scale 1.5 is taller than at 1
@Test func copyLeavesOutPromptAndOutput()
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsUI`. Expected: FAIL.
- [ ] **Step 3:** Implement. `snapshot` uses `ImageRenderer` at 2x and writes `build/snapshots/<name>-<width>-<light|dark>.png`.
- [ ] **Step 4:** Run again. Expected: PASS.
- [ ] **Step 5:** Open the block PNGs and look at them: nothing clipped, crowded or hard to read in either mode. Fix what isn't right.
- [ ] **Step 6:** Commit `feat: theme and reading blocks`.

---

### Task 8: Visual player and scenes

**Files:** Create `Visuals/VisualPlayerModel.swift`, `VisualPlayerView.swift`, `Narrator.swift`, `SceneVisualView.swift`. Test: `VisualPlayerTests.swift`.

**Interfaces — produces:**
```swift
@MainActor public protocol Narrating: AnyObject { func speak(_ text: String) async; func stop() }  // speak returns when finished or stopped
@MainActor public final class SystemNarrator: Narrating                       // AVSpeechSynthesizer
@MainActor @Observable public final class VisualPlayerModel {
  init(visual: Visual, narrator: any Narrating, sleep: @escaping @Sendable (Duration) async throws -> Void)
  var index: Int { get }; var isPlaying: Bool { get }; var narrationOn: Bool; var state: VisualState { get }
  func play(); func pause(); func toggle(); func next(); func previous(); func seek(to: Int); func stop()
  static func duration(of step: VisualStep) -> Duration }
public struct VisualPlayerView: View { init(model: VisualPlayerModel, onTapElement: ((String) -> Void)? = nil) }
```

**Rules:** a step lasts its caption's word count ÷ 2.7 seconds plus 0.8, and at least 2.5 seconds; with narration on, until speech ends plus 0.4. Narration is off at first and the choice is remembered. It speaks `narration`, or the caption if there is none. Playing stops at the last step; Play there starts again from the first. `next`, `previous` and `seek` pause. `stop` pauses and silences.

**View:** title, drawing, caption (space reserved for the longest one, so the page never jumps), then previous, play, next, step dots that can be clicked, and a speaker button. Changes animate over 0.35 seconds. Moves send a labelled dot along the edge in 0.9 seconds. With Reduce Motion, changes are instant and the edge is highlighted instead. VoiceOver reads `alt`, then the caption at each step.

- [ ] **Step 1: Write the failing tests**, using a fake narrator and an instant `sleep`:

```swift
@Test func playsToTheEndAndStops() async    // 4 steps → index 3, isPlaying false
@Test func playAtTheEndRestarts() async
@Test func steppingByHandPauses() async
@Test func stopSilencesNarration() async    // stop() while speaking → narrator.stopCount == 1, index stays put
@Test func seekIsClamped()
@Test func shortCaptionsStayLongEnough()    // one word → 2.5 s; 27 words → 10.8 s
@Test func sceneRendersAtEveryStep() throws // gallery scene, each step, 361 and 680: same size at every step
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsUI --filter VisualPlayer`. Expected: FAIL.
- [ ] **Step 3:** Implement the model, narrator and player view. The view calls `stop()` when it disappears.
- [ ] **Step 4:** Implement `SceneVisualView` from `SceneLayout` frames: boxes are views, edges are drawn in a `Canvas` behind them. Element views carry their id so `onTapElement` works.
- [ ] **Step 5:** Run again. Expected: PASS. Look at the scene PNGs for every step.
- [ ] **Step 6:** Commit `feat: visual player and scenes`.

---

### Task 9: The other seven visuals

**Files:** Create `Visuals/SequenceVisualView.swift`, `LayersVisualView.swift`, `TreeVisualView.swift`, `GridVisualView.swift`, `TimelineVisualView.swift`, `ChartVisualView.swift`, `CodeWalkView.swift`. Modify `VisualPlayerView.swift` (choose the view by kind). Test: `VisualKindTests.swift`.

**Interfaces:** each is `struct XView: View { init(_ content: <Kind>Visual, state: VisualState, onTap: ((String) -> Void)?) }` and uses `VisualMetrics`, so the fit check stays true to what is drawn.

| Visual | Drawn as |
|---|---|
| Sequence | Columns with lifelines; arrows top to bottom, replies dashed, label above the arrow; a message to itself loops on the right |
| Layers | `stack`: slabs, first at the bottom. `wrap`: boxes inside boxes, first outside |
| Tree | Indented outline with connector lines, 18 per level (fits a phone, unlike a wide tree) |
| Grid | Cells in rows, wider by `span`; column and row labels outside |
| Timeline | One row per lane with bars and a time axis; markers are vertical lines. Lane names go above the lane under 560 wide |
| Chart | Swift Charts; rules are dashed lines with labels; direct labels for up to 3 series, otherwise a legend |
| Code walk | Code with the active lines lit and others dimmed; the note beside them, or below under 560 wide |

- [ ] **Step 1: Write the failing tests**

```swift
@Test(arguments: all eight gallery visuals) func rendersAtEveryStep(...) throws
  // 361 and 680, both schemes: exact width, same height at every step
@Test(arguments: same) func somethingChangesBetweenSteps(...) throws   // the saved PNGs of consecutive steps differ
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsUI --filter VisualKind`. Expected: FAIL for seven kinds.
- [ ] **Step 3:** Implement one view at a time, running its test and looking at its PNGs before starting the next. Commit after each: `feat: <kind> visual`.
- [ ] **Step 4:** Run the whole UI package test. Expected: PASS.

---

### Task 10: Quiz and lesson page

**Files:** Create `Quiz/QuizView.swift`, `Quiz/QuestionViews.swift`, `LessonView.swift`. Test: `QuizViewTests.swift`, `LessonViewTests.swift`.

**Interfaces — produces:**
```swift
public struct QuizView: View { init(questions: [Question], onFinish: @escaping (_ correct: Int, _ total: Int) -> Void) }
@MainActor @Observable public final class LessonPageModel {
  init(lesson: Lesson, ref: LessonRef, narrator: any Narrating)
  var players: [String: VisualPlayerModel] { get }   // by block id, top-level and in deeper
  var activeVisual: String?; var isTyping: Bool
  func handle(_ key: PageKey) -> Bool                // enum PageKey: left, right, space. false = not used
  func stopAll() }
public struct LessonView: View { init(model: LessonPageModel, breadcrumb: String, mediaFolder: URL?,
  onRead: @escaping () -> Void, onQuizFinished: @escaping (Int, Int) -> Void) }
```

**Page:** breadcrumb and minutes, title, the point in larger text, "You'll be able to" list, then "Why it exists", "How it works", "Worked example", "What goes wrong", a closed "Go deeper" (hidden when empty), "Check yourself", "Sources" with date checked. `onRead` fires once, when the quiz heading comes into view.

**Quiz:** one question at a time, "2 of 5". Pick, press Check, see right or wrong with an icon and words, the explanation for every option, then Next. Order items move by drag or by up and down buttons. Match uses a menu per row. At the end: score, what "done" needs, and Try again with a new shuffle. Starting again never lowers the best score.

**Keys:** the active visual is the last one clicked, or else the topmost one at least 60% on screen. Left and right step it; Space plays or pauses. `handle` returns false while `isTyping`, or when there is no active visual.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func keysDriveTheActiveVisual()       // right → index 1; space → isPlaying
@Test func keysAreIgnoredWhileTyping()      // isTyping = true → handle(.space) == false and nothing changes
@Test func onlyOneVisualPlaysAtATime()      // playing B stops A
@Test func stopAllStopsEverything()
@Test(arguments: all eight question types) func questionRendersBeforeAndAfterAnswering(...) throws  // 361 and 680
@Test func fullLessonRenders() throws       // both gallery lessons, 680, both schemes; Go deeper closed
```

- [ ] **Step 2:** Run `swift test --package-path Packages/LearningsUI --filter "QuizView|LessonView"`. Expected: FAIL.
- [ ] **Step 3:** Implement the question views, `QuizView`, then `LessonPageModel` and `LessonView`.
- [ ] **Step 4:** Run again. Expected: PASS. Look at the PNGs for all eight questions and both lessons.
- [ ] **Step 5:** Commit `feat: quiz and lesson page`.

---

### Task 11: The Mac app

**Files:** Create `app/project.yml`, `app/Mac/LearningsApp.swift`, `AppModel.swift`, `SidebarView.swift`, `ReaderView.swift`, `app/MacUITests/MainPathTests.swift`, `scripts/check.sh`, `scripts/run-mac.sh`.

**Interfaces — produces:**
```swift
@MainActor @Observable final class AppModel {
  init(roots: [URL], supportFolder: URL)
  var topics: [LoadedTopic] { get }; var selection: LessonKey?; var page: LessonPageModel? { get }
  var saveProblem: String? { get }
  func status(of: LessonKey) -> LessonStatus; func record(_ action: ProgressEvent.Action)
  func nextLesson(after: LessonKey) -> LessonKey?; func unmetPrerequisites(of: LessonKey) -> [LessonRef] }
```

**Behaviour**
- Files: `~/Library/Application Support/Learnings/progress.jsonl` and `Topics/`. Roots are the bundled sample, then `Topics/`. The launch argument `--support-dir <path>` replaces the support folder, for tests.
- Sidebar: topic with percent done, then levels, modules and lessons; each lesson has an empty, half or ticked circle with a spoken label.
- Reader: `LessonView` centred, max 680 wide. Footer: "Mark as done" (or "Mark as not done") and "Next lesson →". If a prerequisite isn't done, a line says "Builds on: <title>" and links to it.
- Opens at the last lesson. Changing lesson calls `stopAll()` first and starts at the top.
- A broken or missing lesson shows its message in the reader. If progress can't be saved, a banner says so and why.
- View menu: Bigger Text ⌘+, Smaller Text ⌘−, Actual Size ⌘0; from 0.9 to 1.5 in steps of 0.1, remembered. Next Lesson ⌘], Previous Lesson ⌘[.
- Window at least 900 × 600, and it remembers its size.

- [ ] **Step 1:** Write `project.yml`: app target `LearningsMac` (product `Learnings`), both local packages, UI test target `LearningsMacUITests`, generated Info.plist, `SWIFT_VERSION: "6.0"`. Run `cd app && xcodegen`. Expected: project created.
- [ ] **Step 2: Write the failing UI test** `readAnswerAndFinish`, using a temporary support folder: open "Every visual"; press → and see the step counter read "2 of"; click into the complete-the-command field and type `docker run`; the field contains the space and the counter hasn't moved; press "Mark as done"; the sidebar row reads "done"; quit, relaunch with the same folder; it still reads "done".
- [ ] **Step 3:** Run `xcodebuild test -project app/Learnings.xcodeproj -scheme LearningsMac -destination 'platform=macOS,arch=arm64' -derivedDataPath build/mac`. Expected: FAIL. macOS may ask once for permission to control the computer: tell the user before running. If the runner hangs for over 3 minutes, stop it, tell the user, and check these steps by hand.
- [ ] **Step 4:** Implement `AppModel`, the sidebar, the reader and the menus.
- [ ] **Step 5:** Write `scripts/check.sh`: run Core tests, UI package tests, a Mac app build, and an iOS build of LearningsUI (`-destination generic/platform=iOS`) at the same time, each with its own build folder and log under `build/`; print one PASS or FAIL line each, show the log of any failure, and exit non-zero if any failed. Write `scripts/run-mac.sh`: generate, build Release, open the app.
- [ ] **Step 6:** Run `scripts/check.sh` and the UI test. Expected: all PASS.
- [ ] **Step 7:** Commit `feat: Mac app`.

---

### Task 12: The real sample lesson, and your check

**Files:** Create `Sources/SampleTopic/Resources/sample/lessons/images-and-layers.json`, `README.md`, `docs/acceptance/stage-1.md`. Modify `sample/topic.json`: title "Docker (sample)"; Basics gets module "Images and containers" with this lesson first, before "Gallery". Test: add to `LessonValidatorTests.swift`.

**Lesson:** "Images, layers and the writable layer", 8 minutes, essential. It sets the standard for everything Claude writes later: short sentences, plain words, no filler.

| Section | Content |
|---|---|
| Point | An image is a stack of read-only layers; a container adds one thin writable layer on top. |
| Why | Shipping and storing a full copy for every app version wastes space and time; shared layers avoid it. |
| How | **Layers visual:** layers build up, then a container adds its writable layer. **Scene:** two containers share one image; one changes a file, which is copied up to its own layer; the other still sees the original. |
| Example | **Code walk** of a small Dockerfile (base, copy dependency list, install, copy source), then `docker image history`. |
| What goes wrong | Deleting a file in a later layer doesn't make the image smaller. Data in the writable layer is lost with the container. Copying source before installing dependencies breaks the cache. |
| Go deeper | How deletions are recorded (whiteout files); Docker 29 and later uses the containerd image store by default on fresh installs. |
| Quiz | single, order (Dockerfile lines for best caching), complete (`docker image ___`), tapDiagram (where does a write go?), diagnose (image didn't shrink after `rm`) |
| Cards | 5 |

**Sources, all checked on 2027-01-01:** docs.docker.com pages on image layers (`/get-started/docker-concepts/building-images/understanding-image-layers/`), storage drivers (`/engine/storage/drivers/`), build cache (`/build/cache/`), `image history` (`/reference/cli/docker/image/history/`), containerd image store (`/engine/storage/containerd/`), and the OCI layer spec (`github.com/opencontainers/image-spec/blob/main/layer.md`).

Docker isn't installed yet, so command output must be shortened from those pages and never made up. Where there is no published output, show the command alone.

- [ ] **Step 1:** Add the test `imagesAndLayersIsValid`: no validator issues, and no fit issues at 361 and 680. Run it. Expected: FAIL, file missing.
- [ ] **Step 2:** Write the lesson, checking each claim against its source page. Run the test. Expected: PASS.
- [ ] **Step 3:** Run `scripts/check.sh` and the UI test. Expected: all PASS.
- [ ] **Step 4:** Run the app and go through the lesson in light and dark mode, at text sizes 0.9 and 1.5, with narration on, and with Reduce Motion on. Fix what looks wrong.
- [ ] **Step 5:** Write `README.md` (what it is, how to run and check it) and `docs/acceptance/stage-1.md` with these questions for the user: Is the look right? Is the lesson clear and the right length? Do the visuals help? Is the narration voice acceptable? Do the quizzes feel useful? What would you change?
- [ ] **Step 6:** Commit `feat: sample lesson`, open the app for the user and ask for their verdict. Stage 2 starts only after it.

---

## Not in this stage

Research engine and usage guard (stage 2); placement check, essentials path, review queue and search (stage 3); labs (stage 4); iPhone app and sync (stage 5). The lesson format already has the fields they need: `essential`, `dependsOn`, `placement`, `cards`.
