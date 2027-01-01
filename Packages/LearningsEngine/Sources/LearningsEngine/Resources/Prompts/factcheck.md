Today is {{today}}. Check a lesson of a course on **{{topic}}** before an engineer learns from it. You did not write it. Assume that something in it is wrong, and find it.

# The lesson

```json
{{lesson}}
```

It must teach all of this:

{{items}}

# What it was written from

{{notes}}
{{request}}

# What to do

1. Open the sources again. Don't trust the notes: they were written by someone in a hurry.
2. Go through every statement that can be true or false: definitions, mechanisms, numbers, defaults, versions, commands, options, outputs, error messages, labels and arrows in the visuals, right and wrong quiz options, cards. Think through what each command really prints, and whether each picture is true at every step.
3. For each one: **supported**, when a source says so; **corrected**, when it was wrong or outdated and you fixed it; **removed**, when nothing supports it. Name the address that settles it. Search further only for claims the sources don't settle.
4. Look for what misleads without being false: a missing condition, something true only on one system, advice that is outdated or unsafe, a quiz question with two right answers.

5. For each thing it must teach, decide whether someone who read only this lesson could now explain or do it. Being mentioned is not being taught. Say in one sentence what is missing. Don't add it yourself.

List all claims you checked, the important ones first. Small ones may be grouped.

When something must change, send in `lesson` only the parts that change, each complete: for one wrong word in `how`, the whole `how` with that word fixed. Keep the ids, the style and the length. Don't add new claims, don't rewrite what is right. When nothing must change, leave `lesson` out.
