# Decision: A file that is not text is named, not read

Status: implemented

## Problem

`read` gave a picture as its bytes: tens of thousands of characters the model
cannot use, kept on the Tape and sent again in every later request. An
unattended run read a 37 KB PNG so (`NOTES.md`). In eleven trials with
deepseek-flash asked to read a PNG, the model got some 36,000 characters of
it each time, then asked the program `file` through `shell`.

## Decision

- **A NUL among the first 8000 characters means it is not text**, as git
  tells. On 938 files of the person's machine no text file of some 620 was
  taken for a binary one, and of some 315 binary files one PDF and one gzip
  file passed as text.
- **The characters are those Emacs decodes**, so UTF-16 text and a
  compressed text file are read as before.
- **The result names the file's size and kind**, the kind in the words of the
  program `file`: for a picture that holds its width and height, which is
  what the model went on to ask. It is a result, not an error: the file is
  there and the call did what it could.
- **Only that start is loaded** before it is refused, so a film does not fill
  Emacs's memory.
- **The same for a buffer that visits such a file**, where the bytes are the
  buffer's text. A buffer of no file is read whatever it holds.

## Alternatives considered

- **Raw bytes as the sign**, that Emacs chose no decoding. Tried on the same
  files: it also finds the PDF, but passes every zip file.
- **A NUL anywhere in the file.** Finds the PDF too, but needs the whole file
  loaded, and refuses a log with one NUL near its end.
- **The kind from the file's extension**, with no outside program. It can be
  absent or wrong, and says nothing of a picture's size.
- **Giving the image itself to a model that takes images** (`NOTES.md`). Not
  built here: it needs the result of a tool to hold an image.

## Consequences

- `superchat-tools.el` grows by 27 lines: its cap rises from 1360 to 1390, the
  total from 8,200 to 8,220.
- A text file with a NUL near its start is refused; `shell` still shows it.
- A binary file with no NUL at its start is still read as text.
- The check is public, `superchat-tool-not-text`, for a tool of another layer
  that reads files itself, as `infer` does.
