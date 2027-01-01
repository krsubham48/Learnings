# Learnings

A Mac app (and later an iPhone app) that teaches a software or AI topic completely, from the basics to advanced, in as little time as possible. You name a topic. The Mac app uses the Claude CLI to research it from good sources and turn it into short lessons that work offline, with step-by-step visuals, worked examples and quizzes.

**Done:** stages 1 and 2, reading and research with Claude. The app finds good sources, makes a checklist of everything they teach and plans the lessons. You check that plan, then judge one finished lesson before the rest is written. Every claim is checked against its source, and a coverage page shows which lesson teaches what. Lessons come with visuals, quizzes and progress from stage 1.
**Next:** review and placement, hands-on labs, and the iPhone app.

## Run it

You need a Mac with macOS 27, Xcode 27 and [XcodeGen](https://github.com/yonaskolb/XcodeGen). Research also needs [Claude Code](https://claude.com/claude-code), signed in. Reading works without it, and offline.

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
| `Packages/LearningsEngine` | Research: runs Claude, checks its answers, keeps to your allowance. Mac only. |
| `app` | The Mac app. `app/Recorded` has answers that stand in for Claude in tests. |
| `docs` | [Design](docs/superpowers/specs/2027-01-01-learnings-design.md), [stage 1 plan](docs/superpowers/plans/2027-01-01-stage-1-mac-reader.md), [stage 1 check](docs/acceptance/stage-1.md), [stage 2 plan](docs/superpowers/plans/2027-01-01-stage-2-research-engine.md), [stage 2 check](docs/acceptance/stage-2.md) |

Your progress is kept in `~/Library/Application Support/Learnings`.

## What Claude may do

Each run can only search the web and read public pages, or has no tools at all. It can't read your files or run commands. A filter stops searches and addresses that contain your account email or user name, and answers that contain them are refused. Research pauses at 80% of the 5-hour allowance and 70% of the weekly one, which you can change in Settings. If Claude Code stops saying how much is used, the app asks you before it goes on.

Research goes on when you close the window, and stops when you quit the app. It waits out a lost connection by itself. A number on the Dock icon means that a topic waits for your decision.

A lesson is a JSON file made only of blocks the app knows how to draw. The app never runs code that came with a lesson.
