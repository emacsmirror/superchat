# Decision: `/undo` puts back, and the messages buffer closes reports

Status: implemented

## Problem

L2 records what an `eval_elisp` call changed in Emacs
([note](../L2/2026-12-16-what-eval-elisp-changed-can-be-put-back.md)) and the
defects of Superchat the model reports
([note](../L2/2026-12-16-the-model-reports-what-is-wrong-with-superchat.md)).
The person had no way to undo the one without asking the model, nor a place
to read and close the other.

## Decision

- **`/undo [id]`** in the chat puts back what the call with that result
  changed; with no id, the calls that can be put back are offered, newest
  first, with the names each changed and which changed again since.
- **Open reports stand in the messages buffer**, among what runs sent: there
  the person already reads what runs nobody watched had to say. `c` closes
  one, asking what fixed it or why it is no defect.
- **An open report is drawn in `warning`** in its conversation; the events
  of a turn are otherwise dimmed.

## Alternatives considered

- **A list of reports in `superchat-views.el`.** A second place to think of
  opening.
- For `/undo`, none was weighed.

## Consequences

- `superchat-messages.el` has 94 lines; its cap rises from 100 to 110.
- `/skills`, a command since it was built, is now in the specification's
  table of commands too.
