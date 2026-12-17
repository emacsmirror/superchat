# Decision: A read of several files is checked file by file

Status: implemented

## Problem

A call of a `read` tool that reads outside the project is decided as a
`write` call, so the person is asked first. The check looked at the `path`
and `buffer` arguments only. L3's `infer` takes several files and buffers in
one call (`paths`, `buffers`, one a line) and sends their text to the
provider: unchecked, `~/.authinfo` among them would leave unasked.

## Decision

The check also takes each line of a `paths` argument and the file behind
each line of a `buffers` argument. One call with one file outside is decided
as a `write` call as a whole. The lines are split by `superchat-tool-lines`,
which the tool must use too, so that what is checked is what is read.
`superchat-tool-path`, which makes a name absolute as `read` does, is public
for the same reason. An entry id needs no check: `recall` reads every entry.

## Alternatives considered

- **One `path` and one `buffer` a call.** Offered to the person: it needs no
  change here, but a question could not cover several files. The person chose
  several.

## Consequences

- Any later tool with a `paths` or `buffers` argument is checked the same
  way without more code.
- The question to the person shows the arguments as one line cut at 200
  characters: a file late in a long list may not be seen in it.
