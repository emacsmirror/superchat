# Decision: The base instructions ask for reports of defects

Status: implemented

## Problem

`report_defect` was there, but the model did not use it unasked: it met a
defect of Superchat, worked round it and said nothing
([the tool](../L2/2026-12-16-the-model-reports-what-is-wrong-with-superchat.md)).
With deepseek-flash, a PNG that `read` gave as bytes was reported in 0 of 6
runs with the tool deferred and 0 of 5 with it offered in every request. A
`read` that showed a buffer older than the file a `shell` command had
changed was reported in 0 of 5 runs, though each run named the stale buffer
in its answer.

## Decision

The base instructions say:

> Superchat is still being built, and its author wants to hear of its
> faults. When a tool of Superchat misbehaves (a result you cannot use, a
> stale or wrong view, an error that does not say why), call
> `report_defect` (load_tools) before you work round it, then go on.

With it, the stale buffer was reported in 5 of 5 runs; in 5 runs whose tools
failed through no defect (`grep` with no match, `ls` of a missing
directory), nothing was reported.

## Alternatives considered

- **One sentence, with no reason and no kinds of fault**: "When a tool of
  Superchat itself gives you something unusable or fails for no fault of
  yours, call `report_defect` (load_tools) before you work round it." The
  PNG was reported in 2 of 5 runs, the stale buffer in 0 of 5.
- **The same text at the end of the system prompt.** The stale buffer was
  reported in 4 of 5 runs; in the fifth Emacs asked whether to edit a
  buffer whose file had changed, and the run waited on that question. The
  base instructions are where the model's way of working is said.
- **The tool offered in every request.** 0 of 5, above.

## Consequences

- The base instructions are 28 lines of their 40. The total line cap rises
  from 8,220 to 8,240, as the person allowed.
- Every request carries 4 more lines, also those of runs with no tools, as
  `/learn` and `infer` make; those cannot call it.
- Five runs a case, one model: the figures show a direction, not a rate.
- A model that reports too readily fills the messages buffer; the person's
  resolutions show it.
