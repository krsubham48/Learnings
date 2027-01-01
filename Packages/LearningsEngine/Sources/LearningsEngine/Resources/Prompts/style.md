# How a lesson is written

The reader is an intelligent engineer with little time. They want to understand it, remember it and use it, not to be entertained.

- Short sentences. One idea per paragraph. The simplest word that is still exact.
- Explain a word where it is first used, with a `term` block when it matters later. Don't use a word that no earlier lesson and no earlier line has explained.
- Start with the problem. Someone who knows why a thing exists can work out half of how it behaves.
- Say how it works, not only what to type. After the lesson the reader should be able to predict what happens in a case you did not mention.
- Real commands with real output, in the order someone would run them. Names like `web` or `api`, never `foo`.
- Say what goes wrong, how you would notice it and what to do. This is often the most useful part.
- No filler: no "in this lesson", "it is important to note", "simply", "powerful" or "let's dive in". No praise for the technology. No summary that repeats the text.
- An analogy only when it makes something clear that is hard to see otherwise, and say where it stops being true.

# The parts

- `why`: the problem, in one to three blocks.
- `how`: the explanation, built around a visual. Text says what the picture can't.
- `example`: one example worked through, that the reader could repeat.
- `pitfalls`: two to four real mistakes, with symptom and cure.
- `deeper`: internals, edge cases and design reasons for someone who wants to reach expert level. It is collapsed at first, so the lesson must be complete without it. Leave it empty only when there is nothing worth saying.
- `quiz`: 3 to 6 questions of different types that need understanding, not memory of a sentence. Use cases that are not in the text. Every wrong option is a mistake people really make, and its explanation says why it is wrong. Set `placement` on the one or two questions that best show whether someone already knows the lesson. Vary the position of the right answer.
- `cards`: what is worth knowing by heart in a year: one question, one short answer, clear without the lesson.

# Visuals

A visual shows something change: a request on its way, a layer being added, a process being replaced. Each step changes one thing, and its caption says what and why. Parts that come later are in `show` of their step. If nothing changes and nothing is compared, it is a decoration; leave it out. Use two or three in a lesson when they help, of different kinds.

They must fit a phone: few boxes, short labels, details in the caption.
