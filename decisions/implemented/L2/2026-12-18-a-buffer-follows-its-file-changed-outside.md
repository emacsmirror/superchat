# Decision: A buffer follows its file when a program outside Emacs changed it

Status: implemented

## Problem

`read`, `edit` and `write` work through the buffer that visits a file. When a
`shell` command changed the file after a tool had visited it, `read` gave the
buffer's older text, and `edit` made Emacs ask `FILE changed on disk; really
edit the buffer?`: with a person there that question held Emacs, in a run
nobody watched it failed with `Cannot resolve conflict in batch mode`
(`NOTES.md`). With deepseek-flash told to edit, run `sed -i`, and edit again,
each of 20 runs met the old text, and 2 of them waited on the question
until they were stopped.

## Decision

- **A buffer with no unsaved changes is reverted first**, as
  `auto-revert-mode` would, by each of the three tools: the file is newer,
  and the buffer holds nothing of the person's that it lacks.
- **The revert is not the tool's change**, so the person typing over its
  text later is not taken for rework of the tool.
- **With unsaved changes nothing is chosen**: both sides hold something the
  other lacks, and only the person knows which to keep. `read` shows the
  buffer, which holds their work, and says so; `edit` and `write` fail and
  say to ask them. Emacs is never left to ask.

## Alternatives considered

- **Reading the file from disk while leaving the buffer old.** `edit` would
  still change the old buffer and save it over the newer file.
- **Saving over the file, or reverting over the person's changes.** Either
  loses one side.
- **Turning on `global-auto-revert-mode`.** It changes the person's Emacs
  for every buffer, and reverts on a timer, not before the tool reads.

## Consequences

- With deepseek-flash: the `sed -i` task went read, edit, shell, edit in 3 of
  3 runs, with no stale text; a buffer holding the person's line while the
  file had another made the run ask which to keep in 3 of 3, and both lines
  stayed.
- `superchat-tools.el` grows by 23 lines: its cap rises from 1390 to 1410,
  the total from 8,240 to 8,260, and the words of this layer's specification
  from 5,360 to 5,440, as the person agreed.
- A revert runs the mode's own revert function and hooks, as a revert by
  the person does.
- `eval_elisp` is not covered: code that visits such a file still meets
  Emacs's questions.
