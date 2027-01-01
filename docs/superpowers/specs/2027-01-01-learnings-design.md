# Learnings: design

Date: 2027-01-01. Status: approved by the user on 2027-01-01.

Marks used below: **[You]** = you asked for it or decided it. **[My call]** = I filled it in; change anything you disagree with.

## 1. What this is and why

Learnings is a Mac app and an iPhone app for learning a software engineering or AI topic completely, from the very basics to expert level, in as little time as possible. **[You]**

You type a topic. The Mac app runs the Claude CLI to research it properly and turns what it learns into offline lessons with text, images, animations and video. The Mac app then teaches the topic in a way that suits a Mac, and the iPhone app in a way that suits a phone. Docker, Kubernetes and Network Security come first. **[You]**

When you finish a topic you should be able to explain it, remember it, and do it hands-on. **[You]**

## 2. Goals, non-goals, anti-goals

**Goals**
- One command, "add topic", takes a topic from a name to a full course.
- Coverage is checked against official documentation and exam syllabi, and any gap is shown.
- No time is wasted: skip what you already know, see the essentials first, review only what is due.
- Everything except links to outside videos and sources works with no internet, on both devices.
- Simple to look at and simple to use. **[You]**

**Not in version 1** **[My call]**
- App Store release, accounts, sharing, or other users.
- Chat with Claude inside a lesson, listening mode, widgets, and adding topics from the phone. All are good later additions.
- Automatic refresh when a technology changes. Version 1 stores each source's date and version so this can be added.
- Running labs on the phone. The phone replays them instead (section 7).

**It has failed if**
- lessons read like long, generic AI text;
- it claims full coverage without showing how that was checked;
- a research run uses up your Claude allowance without warning;
- updating a lesson loses your progress;
- a lab can touch your files or anything on your home network.

## 3. Approaches considered

| | Approach | Trade-off |
|---|---|---|
| A | Claude writes each lesson as a web page | Most visual freedom; inconsistent, cramped on the phone, progress hard to track |
| **B** | **Claude fills in fixed building blocks; the apps draw everything natively** | **Most polished and consistent; visuals limited to the types we build** |
| C | Native lessons with a small web visual embedded for each diagram | Free-form visuals; each needs its own safety and quality check |

**You picked B.** It has two further benefits:
- Claude's output is only data, never code, so nothing from the web can run inside the apps.
- Every diagram can be checked automatically for overlaps and cut-off text at both screen sizes, before you see it.

Its limit is handled with a broad set of visual types (section 4) and a **visual wish list**. When a lesson needs a picture no type can show, the engine uses the closest type and records the gap. That list tells us which type to build next.

## 4. Lessons

### Structure
Topic → four levels (Basics, Core, Advanced, Expert) → modules → lessons. A lesson covers one idea and takes at most 10 minutes. Each lesson lists the lessons it depends on. **[My call]**

Every lesson follows the same order:
1. The point, in one sentence, and what you will be able to do.
2. Why it exists: the problem it solves.
3. How it works, built around at least one visual.
4. A worked example with real commands or code.
5. What goes wrong in practice.
6. "Go deeper": collapsed, for internals and edge cases.
7. Quiz of 3 to 6 questions.
8. Sources, with links and dates.

### Building blocks

**Reading:** heading, paragraph, callout (key idea, pitfall, in practice, analogy), code, terminal (command and output), comparison table, numbered steps, glossary term, image, outside video link, go-deeper section, sources.

**Visuals.** All eight share one player with play, pause, step, scrub, a caption per step, and optional spoken narration:

| Type | Example |
|---|---|
| Scene: boxes, nested groups, arrows, things moving along them | A request travelling through a Kubernetes Service to a pod |
| Sequence | TLS handshake |
| Layers | Image layers; a packet being wrapped for the network |
| Tree | Filesystem, cgroups, certificate chain |
| Grid | Packet header bytes, permission matrix, pods packed onto nodes |
| Timeline | Rolling update |
| Chart | CPU throttling against limit |
| Code walk: highlighted lines with notes | Multi-stage Dockerfile |

Claude describes what is in a visual and what changes at each step, never pixel positions. The apps do the layout: wide on the Mac, top to bottom on the phone.

**Quiz types:** single choice, multiple choice, put in order, match pairs, complete the command, predict the output, tap the part of a diagram, and diagnose a failure. Every answer option has an explanation.

**Review cards:** short question and answer pairs, each tied to a lesson.

### Images and video
- **Animation and video** are made by us: a narrated visual plays like a short explainer, works offline on both devices, and takes almost no space. Narration uses the built-in system voice. **[My call]**
- **Outside videos** are links with a note on what to watch and from which minute. They are not downloaded, for copyright reasons, and they need internet.
- **Images** are saved offline only when the licence allows it, with credit shown. Otherwise the idea is redrawn as one of our visuals.
- Lesson text is written in our own words, with sources cited and only short quotes.

## 5. How a topic is researched

Each step saves its result to disk before the next one starts. Quitting the app, losing internet or hitting a usage limit loses at most the step in progress.

1. **Syllabus.** Collect the contents of official docs, exam syllabi, standards, respected books and courses. Merge them into a checklist of everything a complete course must cover, with the source of each item. Arrange it into modules and lessons.
2. **You check the syllabus.** Add, remove or reorder, then press Start. It takes about a minute, and everything after this is what uses your allowance. **[My call]**
3. **Sources.** For each module, find and read the best material, and save notes with links and dates. Ranking: official docs and standards, then maintainers and original authors, then respected books, courses and talks, then everything else. Claude cannot watch videos, so talks count only when a transcript can be read.
4. **Write** each lesson from those notes, in the block format.
5. **Check the format** in code: valid structure, every reference resolves, visuals fit both screens, length limits. Failures go back to Claude with the exact errors, at most twice. After that the lesson is marked "needs attention", not hidden.
6. **Check the facts.** A separate Claude run that did not write the lesson compares each claim and command with the sources and corrects or removes what it can't support.
7. **Build and prove the labs** (section 7).
8. **Gap check.** Compare finished lessons with the checklist from step 1, write what is missing, and repeat once. Anything still missing appears on the topic's Coverage page.

Lessons appear in the library as they finish, so you can start Basics while Expert is still being written.

### First-topic syllabus anchors
The engine finds these itself. They are listed so we can judge whether its first results are complete.
- **Docker:** Docker docs, the OCI specifications, and the Docker Certified Associate study guide. Sources disagree about that exam's current status, so it is a topic list and not an authority.
- **Kubernetes:** Kubernetes docs, plus the CNCF curricula for KCNA, KCSA, CKA, CKAD and CKS (the last three are at v1.37).
- **Network Security:** CompTIA Security+ SY0-801 (launched November 2026), NIST publications, the relevant RFCs, OWASP and MITRE ATT&CK.

### Running the Claude CLI
- The app runs your installed `claude` in the background under your existing login. A test run worked from a bare environment like the one a Mac app starts with.
- It can use only web search and web reading. It gets no shell and no file access, so a malicious web page cannot make it act on your Mac. Your plugins, hooks and personal settings are switched off for these runs.
- **Privacy lock.** The CLI always tells Claude your account email, and no documented setting turns that off. So a check of our own runs before every search and page visit, and blocks it if it contains your email or Mac user name, or points at your home network. **[My call, added 2027-01-01 after testing]**
- Answers come back as structured data that matches our lesson format.
- **Usage guard.** The CLI reports how much of your 5-hour and weekly allowance is used, and when each resets. The app shows both, pauses at 80% of the 5-hour window or 70% of the weekly one, and continues after the reset. You can change both limits. **[My call]**
- **Pilot first.** For a new topic, the app finishes one lesson, measures what it used, and estimates the whole topic before continuing. **[My call]**
- Up to three jobs run at once. The strongest model does the syllabus, writing and checking; a cheaper one gathers sources. Both can be changed in Settings. **[My call]**

## 6. Learning in the app

- **Skip what you know.** A topic opens with an optional placement check using questions from its own quizzes. Modules you pass are marked "known" and stay readable.
- **Essentials path.** Lessons are marked essential or complete. Essentials gives you a working understanding quickly; Complete adds everything else. Both show the time left.
- **Done** means you have read the lesson and scored at least 80% on its quiz. You can also mark it done yourself.
- **Mastered** means the module's lessons are done and its lab is passed. A module with no lab is mastered when its lessons are done and its review cards are no longer being missed.
- **Review.** Finished lessons add their cards to a daily queue scheduled with FSRS, a modern spaced-repetition method with an open-source Swift version. Wrong quiz answers add a card too. The daily queue is capped at 15 minutes.

Quizzes and spaced review are central because the evidence for them is good: meta-analyses report moderate gains for both, although most of those studies measured factual recall. The labs are there to build the practical skill.

### Mac
```
┌ Learnings ──────────────────────────────────── ⌘K Search ┐
│ Today      │ Kubernetes › Core › Services      6 min      │
│ Review  12 │                                              │
│            │ A Service gives a changing set of pods one   │
│ Docker 64% │ stable address.                              │
│ Kubernetes │                                              │
│  Basics  ✓ │  ┌────────────────────────────────────────┐  │
│  Core    ◐ │  │ client ──● Service ──▶ pod A           │  │
│  Advanced  │  │                   └──▶ pod B           │  │
│  Expert    │  └────────────────────────────────────────┘  │
│ Net Sec    │   ▶  ●──●──○──○   3. Service picks a pod     │
│            │                                              │
│ + Topic    │ [ Open lab ]                   Next lesson → │
└────────────┴──────────────────────────────────────────────┘
```
- Sidebar, comfortable reading column, and full keyboard control: arrows to step visuals, Space to play, ⌘K to search everything.
- A lab opens beside the lesson: instructions on one side, a real terminal on the other.
- A Research screen shows the current step, lessons finished, usage and anything needing attention.
- "Report a problem" on any lesson sends your note to Claude, which rewrites and rechecks that lesson.
- A Coverage page per topic shows each checklist item, where it came from and which lesson covers it.

### iPhone
```
┌───────────────┐  ┌───────────────┐  ┌───────────────┐
│ Today         │  │ Services  4/9 │  │ Review   3/12 │
│               │  │    client     │  │               │
│ Continue      │  │      ●        │  │ What decides  │
│ Services 4/9  │  │   Service     │  │ which pods a  │
│               │  │    ↙   ↘      │  │ Service uses? │
│ Review        │  │  pod A  pod B │  │               │
│ 12 cards · 6m │  │               │  │  tap to show  │
│               │  │ It picks one  │  │               │
│ Today Topics  │  │ ready pod.    │  │ Again   Good  │
│ Review        │  │  ○ ○ ● ○ ○ →  │  │               │
└───────────────┘  └───────────────┘  └───────────────┘
```
- A lesson becomes a series of screens with one idea each. Swipe to move, tap to step a visual, turn the phone for a full-screen visual.
- Three tabs: Today, Topics, Review. Everything is reachable with one thumb, and useful in five spare minutes.

**Look [My call]:** system fonts, plenty of space, one accent colour, and the same few colours with fixed meanings in every visual. Light and dark mode. Text size and reduced-motion settings are respected.

## 7. Labs

- Labs run in a **separate practice Linux machine** on your Mac, using Colima with its own profile. It has Docker, Kubernetes (kind) and network tools inside. Nothing else on your Mac is changed, and Reset rebuilds it from scratch.
- **Isolation:** Colima normally gives its machine write access to your whole home folder. We turn that off, so labs cannot see your files. We also stop it editing your SSH settings or changing your default Docker setup. A firewall rule blocks the practice machine from reaching your home network.
- **Network security labs** attack and defend only practice containers on a private network inside that machine.
- **Three kinds:** guided (follow along), challenge (reach a goal), and broken (find and fix the fault). Hints are revealed one at a time, then the full solution.
- **Every lab is proven before you see it.** The app runs setup and confirms the check fails, runs the solution and confirms the check passes, then resets. A lab that doesn't behave this way goes back for repair.
- **On iPhone**, the recorded commands and output from that proof become a replay: predict the next command or its result, then see it.
- Needs Colima and the Docker command-line tool from Homebrew. Both are free and open source. The app's setup screen explains this and installs them only when you click. Lessons work without them.

## 8. Mac to iPhone

- Topics and progress sync through your private iCloud, using your paid Apple developer account. Nothing goes to any other server.
- The Mac writes lessons. Both devices record progress. Each action is saved as its own event, so using both offline never overwrites anything.
- The phone downloads whole topics for offline use, and you can remove one to free space.
- Lessons and questions keep the same identity when rewritten, so progress survives updates.

**What leaves your Mac:** topic names and research prompts go to Anthropic through the Claude CLI, searches and page visits go to the web, and lessons and progress go to your iCloud. No analytics.

## 9. How it is built

Swift and SwiftUI, in `Apps/Learnings`, with the project generated by XcodeGen as in Focus and Jarvis. Mac app for macOS 27, iPhone app for iOS 26.5 and later. Bundle IDs under `io.github.krsubham48`.

| Part | Job | Used by |
|---|---|---|
| LearningsCore | Lesson format, checks, quizzes, progress, review schedule. No UI. | both |
| LearningsUI | Draws every block and visual | both |
| LearningsSync | iCloud sync (CKSyncEngine) | both |
| LearningsEngine | Claude CLI runs, research steps, saved job queue | Mac |
| LearningsLabs | Practice machine, lab checks, terminal (SwiftTerm, MIT licence) | Mac |

- The Mac app is not sandboxed, because it has to start `claude` and Colima. That rules out the Mac App Store.
- A topic is a folder of JSON files plus images, with a format version number.
- Both apps must use the same iCloud environment (development or production), or they will not see each other's data.
- The Mac stays awake during a research run while plugged in.

**Testing:** unit tests for the format, checks, progress and scheduling; the engine against recorded CLI output, so tests use no allowance; every visual type rendered at Mac and phone sizes; two-device sync tests including offline conflicts; UI tests for the main path on each app.

## 10. Build order

Each stage ends with something you can use and judge.

1. **Mac reader.** Lesson format, all blocks and visuals, quizzes, one hand-written sample lesson. *You check: does it look and feel right?*
2. **Research engine, Docker pilot.** Syllabus plus one full lesson. *You check: is the lesson good enough, and is the usage estimate acceptable?* If not, we adjust and repeat the pilot. Only then does the rest of Docker run, without labs for now.
3. **Learning tools.** Placement check, essentials path, review queue, search.
4. **Labs.** Practice machine, terminal and proven Docker labs, including a test that the practice machine really cannot reach your files or home network.
5. **iPhone app and sync.** Installed on your phone with Docker complete.
6. **Kubernetes and Network Security**, generated by the finished app.

**Version 1 is done when** all three topics are in both apps; each has a Coverage page with no unexplained gaps; every lab is proven; the phone teaches in airplane mode; and a new topic can be added without changing code.

## 11. Known risks

| Risk | What we do |
|---|---|
| Three full topics may take many days of allowance | Pilot estimate, usage guard, resumable runs, essential lessons written first |
| Claude writes something wrong | Separate fact check, sources on every lesson, proven labs, a "report a problem" button that rewrites that lesson |
| A visual idea doesn't fit any type | Closest type plus the visual wish list |
| A Claude CLI update changes its output | All CLI handling in one place, tested against recordings; the app stops with a clear message |
| Kubernetes labs are too heavy | This Mac has 24 GB of memory; the practice machine is capped at 8 GB and runs only while a lab is open |

## 12. Left to the builder

Exact data fields, prompts, layout method for visuals, search index, firewall rules, file names, and the contents of the practice machine.

## Sources checked

- Claude CLI 2.1.358, tested on this Mac: background web research, structured answers, resuming, launching from a bare environment, usage reporting.
- [Colima settings](https://github.com/abiosoft/colima/blob/main/embedded/defaults/colima.yaml) and [start options](https://github.com/abiosoft/colima/blob/main/cmd/start.go)
- [CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5)
- [CNCF curricula](https://github.com/cncf/curriculum)
- [CompTIA Security+ V8](https://www.comptia.org/en/certifications/security/v8/)
- [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm), [swift-fsrs](https://github.com/open-spaced-repetition/swift-fsrs)
- [Meta-analysis of ten learning techniques](https://www.doi.org/10.3389/feduc.2021.581216), [spacing and retrieval in STEM courses](https://doi.org/10.1186/s40594-024-00468-5)
