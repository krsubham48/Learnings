# Learnings

A Mac app (and later an iPhone app) that teaches a software or AI topic completely, from the basics to advanced, in as little time as possible. You name a topic. The Mac app will use the Claude CLI to research it from good sources and turn it into short lessons that work offline, with step-by-step visuals, worked examples and quizzes.

**Now:** stage 1, the Mac reader. It opens lessons, plays visuals, runs quizzes and remembers progress. It comes with one real lesson about Docker images, and a gallery of every building block.
**Next:** research with Claude, then review and placement, hands-on labs, and the iPhone app.

## Run it

You need a Mac with macOS 27, Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
scripts/run-mac.sh       # build and open the app
scripts/check.sh         # run every test and build
scripts/check.sh --ui    # the same, plus a test that uses the real app and moves the mouse
```

Tests save pictures of every screen in `build/snapshots/`.

## Where things are

| Folder | What is in it |
|---|---|
| `Packages/LearningsCore` | Lesson format, checks, quiz marking, progress. No screens. |
| `Packages/LearningsUI` | Everything you see in a lesson. Shared by both apps. |
| `app` | The Mac app |
| `docs` | [Design](docs/superpowers/specs/2027-01-01-learnings-design.md), [stage 1 plan](docs/superpowers/plans/2027-01-01-stage-1-mac-reader.md), [stage 1 check](docs/acceptance/stage-1.md) |

Your progress is kept in `~/Library/Application Support/Learnings`.

A lesson is a JSON file made only of blocks the app knows how to draw. The app never runs code that came with a lesson.
