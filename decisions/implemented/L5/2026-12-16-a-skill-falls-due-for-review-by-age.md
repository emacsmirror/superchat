# Decision: A learned skill falls due for review by its age

Status: implemented

## Problem

A skill /learn saved stayed for good. `/skills review` found repeated entries
and a changed package version
([what dreaming finds](2026-11-21-dreaming-finds-what-a-skill-needs-and-the-person-acts.md)),
never that nobody uses a skill. Each one costs a line of every system
prompt, and its tools are offered to be loaded.

Autolith (https://github.com/lambda-symbolics/autolith, its
`docs/annealing.org`) lets each procedure fall due after a number of model
turns times its age, and keeps, revises or retires it. The person chose to
build the idea.

## Decision

- **The clock is runs, of every scope, not uses.** In 236 runs of the
  person's, no skill tool was called and a `SKILL.md` was read twice: a clock
  of uses would never strike.
- **Due after 100 runs times the age**, `superchat-skills-due-runs`. The
  person made about 12 runs a day, so about eight days.
- **A change makes a skill young**: the count starts at the latest change of
  `SKILL.md` or `interface.eld`, at age one, whoever changed it.
- **The person decides, with a key.** `k` keeps, `x` retires, `RET` opens the
  file to revise it. With no key nothing is written and the skill stays due.
- **A keep adds to the age only when a run used the skill**, as the person
  chose: an unused skill is asked about every 100 runs until it is retired.
- **Retiring moves the directory** to `skills/.retired/NAME/`. What L3 reads is
  `skills/*/SKILL.md`, so the skill leaves the catalog and its tools with no
  change there, and the person can move it back.
- **`review.eld` beside the skill** keeps each decision and the runs that had
  used it.

## Alternatives considered

- **A keep always adds to the age.** Offered to the person: an unused skill
  would be asked about less and less.
- **Age on the Tape, as an `event`.** A skill of the user's directory has no
  timeline or scope, and the record should move with a retired skill.
- **Counting days.** Time away is no evidence about a skill.
- **A model judges each due skill.** Most have no run that used them, so there
  is nothing to judge by. Suggestions from runs are the matter of
  [another note](../../proposed/L5/2026-12-03-review-skills-against-their-runs-and-revisions.md).
- **The review kept in `superchat-learn.el`.** Offered to the person, who
  chose a module of its own.

## Consequences

- Used means used, not used well: a tool that fails each time still makes
  its skill older.
- The time of a file is the time of a change: a copy or a checkout that does
  not keep times makes every skill young.
- A due skill left alone brings dreaming's notice every day.
- With more than `superchat-context-skills-listed` skills the model is told to
  search under `skills/`, which reaches `skills/.retired/` too.
- Runs of timers count, so many timers bring skills due sooner.
