# Decision: The model reports what is wrong with Superchat

Status: implemented

## Problem

When a tool of Superchat failed the model, the model worked round it and
said nothing. The person found the defect only by reading the Tape: `read`
gave a 37 KB PNG as text; `edit` failed after a `shell` command rewrote the
file, in about one unattended run in nine; `grep` answered `grep exited
with status 2` with no message. The model had the evidence each time, and
nothing let it hand that over.

Autolith (https://github.com/lambda-symbolics/autolith, "Papercuts" in its
`docs/agent-reference/image-and-incidents.org`) gives its agent
`papercut.report` for this: a concrete defect of the harness, never of the
project being built, expected against observed, facts apart from guesses, no
duplicates, filed before any repair. The person chose to build the idea.

## Decision

- **An `event` of type `report`**, on the timeline that met the defect:
  title, expected, observed and cause in its text, the entries that show it
  in `:refs`, at least one. Its first line is the one line a person reads;
  the rest stays searchable with `recall`.
- **The tool `report_defect`**, of class `read`, since it only appends to the
  Tape: a run nobody watches files too.
- **Deferred**, as the person chose: the catalog's one line reminds the
  model, and the description costs room only once loaded.
- **The description lists the open titles**, newest first, at most 20, so a
  defect is not filed twice.
- **Only the person closes**, through `superchat-recall-report-close`, with
  what fixed it or why it is no defect. L5 shows the open reports.
- Reports cover every timeline and scope: a defect belongs to Superchat, not
  to a project. They enter no request.

## Alternatives considered

- **Offered in every request**, as `recall` and `note` are. Offered to the
  person; not taken: a defect is met rarely, and a tool always on display
  invites routine use.
- **A `note`.** It would enter the catalog of notes of its scope, and
  dreaming reviews and retires notes.
- **The open titles in the system prompt.** Every request would carry them.
- **Dreaming, or the timers buffer, summarising open reports.** Dreaming
  works on one scope; the timers buffer lists what will fire.
- **A command that copies a report as a line of `NOTES.md`.** Such a line
  starts with the layer, which the author judges, not the model.

## Consequences

- `superchat-recall.el` grows by 66 lines; its cap rises from 200 to 210.
- The catalog takes a description's first sentence by calling its function,
  so each request of a conversation that has not loaded the tool runs one
  query over the `event` rows. Should that be slow, the list moves into the
  tool's answer.
- Nothing but the catalog line keeps the model from working round a defect
  in silence. The resolutions the person writes show how many reports were
  no defect.
- The same defect worded twice is two reports.
- A report filed at night waits until the person opens the buffer that lists
  it.
- A report holds the person's paths and text; one copied into a public issue
  needs the person's eye first.
