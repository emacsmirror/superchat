# Decision: What eval_elisp changed in Emacs can be put back

Status: implemented

## Problem

`eval_elisp` evaluates the model's code in the running Emacs and left no
way back. A call that redefines a function, sets a global variable or adds
advice changes Emacs until it exits. The Tape keeps the code, never what
the code replaced, so the model could only guess the old definition, and
the person had to find it by hand or restart Emacs. A call that fails
halfway, or that the watchdog stops
([a process outside Emacs stops eval_elisp](2026-12-13-eval-elisp-stopped-by-a-watchdog.md)),
leaves what its first forms defined in place, and that is what is most
worth taking back.

Autolith (https://github.com/lambda-symbolics/autolith, "Live mutation" in
its `docs/architecture.org`) journals each change of its live image:
`self.define` and `self.set` install one, `self.discard` reverses one. The
person chose to build the part Superchat lacked: knowing what a change
replaced, and putting it back.

## Decision

- **What is recorded.** Two cells of a symbol: its function cell and its
  default value. Before the first form runs, `eval_elisp` takes both cells
  of every symbol that has any (`mapatoms`). After the last, by value,
  error, stop or quit, a symbol's cell is a change when it is no longer
  `eq` to what it was and the symbol is written in CODE or was defined by it.
  `current-load-list` is bound to nil while the forms run, so every
  definition leaves its name there, also those macros generate. What a file
  loaded during the call defines is left out: a load is not undone.
- **Where it lives.** In memory, under the timeline and the `tool` entry's
  id, until Emacs exits; `superchat-tool-call`, which alone knows the id,
  attaches it as it does the watches of rework.
- **What the model sees.** The result ends with the names that changed and
  that `undo_elisp` puts them back.
- **Putting back.** `superchat-tool-undo` restores each cell that is still
  as the call left it. One changed since, by the person, another run or a
  later call, stays and is named. What stayed or failed keeps its place in
  the record, so undoing a later call first and this one again still gives
  the original. An `undo` event says what happened.
- **Through `custom-set`.** The person chose that a variable with that
  property is restored through it, so a global minor mode is really turned
  off. Values are restored before functions, since turning a mode off calls
  its function.
- **The model may undo.** The person chose to give the model `undo_elisp`,
  deferred and of class `exec`, as `eval_elisp` is: at `ask` the person is
  asked. It reaches only its own timeline.
- `superchat-tool-changes` lists the records for a command of L5.

## Alternatives considered

- **Undo for the person alone.** Offered; the person chose the model too.
- **Restoring always with `set-default`.** Offered; it runs no code of a
  package, but leaves a mode's effects on while its variable says off.
- **Tools that journal, as `self.define` and `self.set`.** A second path to
  what `eval_elisp` does breaks rule 10.
- **Recognising definition forms by reading the code.** Misses a definition
  inside `let` or a called function, and what `cl-defstruct` or
  `define-minor-mode` generate.
- **Every changed cell, without the filter.** Emacs changes globals of its
  own during any call (`gc-elapsed`, `timer-list`): a batch run with one
  changed function showed 15 changed cells. Putting those back would do
  harm.
- **Old values on the Tape.** Closures and byte code cannot be stored, and
  mean nothing in another Emacs.
- **A module of its own.** The record is attached in `superchat-tool-call`,
  and for rework the person decided that code under 500 lines gets no new
  file.

## Consequences

- `superchat-tools.el` grows by about 155 lines, more than the 110
  estimated; its cap rises from 1200 to 1360, with the few lines of the
  check on `paths` and `buffers`
  ([a read of several files](2026-12-16-a-tool-may-name-several-files.md)).
- A call costs about 13 ms more with 103,000 symbols that have a cell
  (compiled, Emacs 32.0.50). Emacs 30.1 was not measured.
- Not covered: buffer-local values, symbol properties, what is changed in
  place (a keymap, a hash table), a global that a called function sets under
  a name CODE does not write (`load-theme`), timers, processes, files. The
  description says so. L3's skill tools and L4's Lisp steps do not go
  through `eval_elisp` and are not covered either.
- A variable the code made local to every buffer that sets it
  (`defvar-local`) cannot lose its default value again; it is named under
  `failed`.
- A hook or timer that holds the new function object keeps it after the
  undo. Old values stay alive as long as their record.
- The `recipes` view still offers code that was put back, so `/learn` can
  learn it.
