# Decision: A learned skill is checked in a clean Emacs before its tools are made

Status: implemented

## Problem

A skill /learn saved calls the functions of a package. The only sign that it
had gone stale was the package's version. A library can rename a function
and keep its version, and a form can call a function that only the running
Emacs has, since `eval_elisp` defined it there. Either way the skill's tool
failed only when a later run called it.

Autolith (https://github.com/lambda-symbolics/autolith, "Live mutation" in
its `docs/architecture.org`) loads what it is about to persist in a clean
process first, and checks that the functions that matter are still there.
The person chose to build the idea.

## Decision

- **A child Emacs gets names, never a form of the skill.** It loads the
  libraries and says which of the functions named with the skill's prefix
  are not defined. Nothing of the skill runs there.
- **Only functions of the skill's package.** `emacs -Q` has no init file and
  activates no package: every other package's functions would read as
  missing.
- **A missing function makes no tool**, as the person chose. `SKILL.md` is
  saved; only the entry of `interface.eld` is not made, as for a `write`
  entry with a hole of unclear origin.
- **Not checked is not a pass.** When the child could not tell (it was
  stopped, or a library did not load), the draft makes no tool either, and
  the header line says why.
- **`C-c C-c` waits for the answer**, with a `user-error`, rather than saving
  something the check would have refused.
- **`/skills review` checks every skill**, one after another, so that many
  skills do not start many Emacsen at once.
- It runs through `superchat-lint-check`: the way Superchat already runs a
  command with a limit and reads what it says.
- **A module of its own**, `superchat-skills.el`, as the person chose: the
  files of a saved skill, this check, its age and its review.
  `superchat-learn.el` drafts. `superchat-learn-review` and
  `superchat-learn-dream` became `superchat-skills-review` and
  `superchat-skills-dream`.

## Alternatives considered

- **Refusing the whole save**, or **only warning and making the tool.**
  Offered to the person.
- **Running or compiling the forms in the child.** A `write` form would have
  its effect; compiling expands the forms' macros and was noisy when tried.
- **Asking the running Emacs.** It has what was defined by hand and what an
  upgrade has since removed.
- **Checking while dreaming.** A function dreaming calls must answer at once;
  its notice of a changed version leads to the review, which checks.

## Consequences

- `superchat-learn.el` went from 860 to 682 lines, cap 720;
  `superchat-skills.el` has 473, cap 480, with the age of a skill
  ([note](2026-12-16-a-skill-falls-due-for-review-by-age.md)).
- Tried on the `calendar` library with Emacs 32.0.50: 0.2 s for one skill.
- A function that is defined but changed its arguments passes.
- A function passed as `#'name`, not called, is not looked for.
- A skill whose package this Emacs has not loaded is checked from the
  skill's own library and its `require` forms: a function in another file of
  the package may read as missing until a form requires that file.
