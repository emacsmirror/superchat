;;; superchat-skills.el --- The skills /learn saved: files, checks, review -*- lexical-binding: t; -*-

;;; Commentary:

;; A skill is a directory, skills/NAME/, with a SKILL.md and Lisp data beside
;; it.  This file reads and writes those files, checks in a clean Emacs that
;; what a skill calls is still defined, counts the runs since the person last
;; looked at it, and shows the review where they keep, change or retire it.

;;; Code:

(require 'cl-lib)
(require 'subr-x)
(require 'lisp-mnt)
(require 'superchat)
(require 'superchat-tape)
(require 'superchat-lint)
(require 'superchat-agent)
(require 'superchat-timer)

(defconst superchat-skills--block "^```elisp\n\\(\\(?:.\\|\n\\)*?\\)\n?```[ \t]*$"
  "An elisp block of a skill; group 1 is its code.")

(defun superchat-skills--blocks (text)
  "The trimmed code of each elisp block of TEXT."
  (let (codes)
    (with-temp-buffer
      (insert text)
      (goto-char (point-min))
      (while (re-search-forward superchat-skills--block nil t)
        (push (string-trim (match-string 1)) codes)))
    (nreverse codes)))

(defun superchat-skills--version (prefix)
  "The version in the header of the library PREFIX, Emacs's for one of its
own, or nil."
  (when-let* ((file (locate-library (concat (superchat-skills--name prefix) ".el"))))
    (or (with-temp-buffer
          (insert-file-contents file nil 0 4000)
          (lm-version))
        ;; A library that comes with Emacs has the Emacs's version.
        (and (file-in-directory-p file lisp-directory) (concat "Emacs " emacs-version)))))

(defun superchat-skills--name (prefix)
  "The skill's name for package PREFIX: PREFIX without a trailing dash."
  (string-remove-suffix "-" prefix))

(defun superchat-skills--file (prefix)
  "Where the skill of PREFIX is saved."
  (expand-file-name (format "skills/%s/SKILL.md" (superchat-skills--name prefix))
                    superchat-directory))

(defun superchat-skills--beside (prefix name)
  "The file NAME beside PREFIX's skill."
  (expand-file-name name (file-name-directory (superchat-skills--file prefix))))

(defun superchat-skills--read-data (file)
  "The Lisp data of FILE, or nil when there is none."
  (when (file-exists-p file)
    (with-temp-buffer (insert-file-contents file) (read (current-buffer)))))

(defun superchat-skills--write-data (file data)
  "Write DATA to FILE as Lisp data."
  (make-directory (file-name-directory file) t)
  (with-temp-file file (prin1 data (current-buffer))))

(defun superchat-skills--old-version (text)
  "The `version:' of the skill TEXT, or nil."
  (and (string-match "^version: \\(.*\\)$" text) (match-string 1 text)))

(defun superchat-skills--forms (code)
  "The forms of CODE in order; nil when it does not read."
  (let ((pos 0) out)
    (condition-case nil
        (while t
          (let ((r (read-from-string code pos))) (push (car r) out) (setq pos (cdr r))))
      (end-of-file nil)
      (invalid-read-syntax (setq out nil)))
    (nreverse out)))

(defun superchat-skills--canon (forms)
  "FORMS with each local variable of a `let', `let*' or `lambda' renamed in
the order it is bound, for comparing two forms."
  (let ((n 0))
    (cl-labels ((walk (x names)
                  (cond ((symbolp x) (or (cdr (assq x names)) x))
                        ((not (consp x)) x)
                        ((eq (car x) 'quote) x)
                        ((and (memq (car x) '(let let*)) (listp (cadr x)) (proper-list-p x))
                         (let* ((inner names)
                                (binds (mapcar (lambda (b)
                                                 (let* ((var (if (consp b) (car b) b))
                                                        (init (and (consp b) (walk (cadr b) (if (eq (car x) 'let*) inner names))))
                                                        (new (intern (format "v%d" (cl-incf n)))))
                                                   (push (cons var new) inner)
                                                   (list new init)))
                                               (cadr x))))
                           (cons (car x) (cons binds (mapcar (lambda (y) (walk y inner)) (cddr x))))))
                        ((and (eq (car x) 'lambda) (listp (cadr x)) (proper-list-p x))
                         (let* ((inner names)
                                (args (mapcar (lambda (a)
                                                (if (memq a '(&optional &rest)) a
                                                  (let ((new (intern (format "v%d" (cl-incf n)))))
                                                    (push (cons a new) inner) new)))
                                              (cadr x))))
                           (cons 'lambda (cons args (mapcar (lambda (y) (walk y inner)) (cddr x))))))
                        ((proper-list-p x) (mapcar (lambda (y) (walk y names)) x))
                        (t (cons (walk (car x) names) (walk (cdr x) names))))))
      (prin1-to-string (mapcar (lambda (f) (walk f nil)) forms)))))

(defun superchat-skills--core (code)
  "The key of entry CODE without `progn' and top-level `require' forms."
  (let ((forms (superchat-skills--forms code)))
    (when (and (null (cdr forms)) (eq (car-safe (car forms)) 'progn))
      (setq forms (cdar forms)))
    (superchat-skills--canon (seq-remove (lambda (f) (eq (car-safe f) 'require)) forms))))

(defun superchat-skills--same-entry-p (a b)
  "Non-nil when interface entries A and B run the same code but for `require's."
  (equal (superchat-skills--core (plist-get a :code)) (superchat-skills--core (plist-get b :code))))

;;;; A clean Emacs: is what a skill calls still defined?

(defun superchat-skills--calls (forms)
  "The head of each list in FORMS that is a call, macros and special forms too."
  (let (calls)
    (cl-labels ((each (list) (while (consp list) (walk (pop list))))
                (walk (x)
                  (cond ((or (not (consp x)) (eq (car x) 'quote)))
                        ((consp (car x)) (each x))
                        ((not (symbolp (car x))) (each (cdr x)))
                        (t (push (car x) calls)
                           (if (not (memq (car x) '(let let*)))
                               (each (cdr x))
                             (dolist (b (ensure-list (cadr x))) (when (consp b) (each (cdr b))))
                             (each (cddr x)))))))
      (each forms))
    (delete-dups (nreverse calls))))

(defun superchat-skills--library (function)
  "What a clean Emacs loads to have FUNCTION as this Emacs has it, or nil."
  (when-let* ((file (symbol-file function 'defun)) (base (file-name-base (string-remove-suffix ".gz" file))))
    (if (locate-library base) base (file-name-sans-extension file))))

(defun superchat-skills--probe-forms (prefix forms functions)
  "The program, data but for its own code, that looks for FUNCTIONS of FORMS.
It loads the library of PREFIX's skill, what FORMS `require', and the file
each function is from here; it never holds a form of the skill."
  (let ((name (superchat-skills--name prefix))
        (features (cl-loop for f in (append (mapcan (lambda (f) (and (eq (car-safe f) 'progn) (copy-sequence (cdr f))))
                                                    forms)
                                            forms)
                           for feature = (and (eq (car-safe f) 'require) (cadr (car-safe (cdr f))))
                           when (and feature (symbolp feature)) collect feature)))
    `((setq load-path ',load-path)
      ,@(and (locate-library name) `((load ,name nil t)))
      (mapc #'require ',features)
      (let (gone)
        (pcase-dolist (`(,f . ,library) ',(mapcar (lambda (f) (cons f (superchat-skills--library f))) functions))
          (when (and library (or (not (fboundp f)) (autoloadp (symbol-function f))))
            (load library t t))
          (when (or (not (fboundp f)) (autoloadp (symbol-function f))) (push f gone)))
        (when gone
          (princ (format "Not defined: %s\n" (mapconcat #'symbol-name (nreverse gone) " ")))
          (kill-emacs 1))))))

(defun superchat-skills--probe (prefix forms on-done)
  "Look in a clean Emacs for each function named with PREFIX that FORMS call.
ON-DONE gets (MISSING WHY): the functions not defined there, or, when it could
not tell, why.  Return a function that stops it, after which ON-DONE is not
called; nil when there was nothing to look for."
  (let* ((own (cl-loop for f in forms when (memq (car-safe f) '(defun defmacro)) collect (cadr f)))
         (functions (seq-filter (lambda (f)
                                  (and (string-prefix-p prefix (symbol-name f)) (not (memq f own))
                                       ;; The head of a clause or binding may be a variable.
                                       (or (fboundp f) (not (boundp f)))))
                                (superchat-skills--calls forms))))
    (if (null functions) (progn (funcall on-done nil nil) nil)
      (let* ((file (make-temp-file "superchat-skill-" nil ".el"))
             (stop (with-temp-buffer
                     (setq default-directory temporary-file-directory)
                     (let ((coding-system-for-write 'utf-8-unix) (print-length nil) (print-level nil))
                       (insert ";;; -*- lexical-binding: t; -*-\n")
                       (dolist (form (superchat-skills--probe-forms prefix forms functions))
                         (prin1 form (current-buffer)))
                       (write-region nil nil file nil 'silent))
                     (erase-buffer)
                     (let ((superchat-lint-functions
                            (list (superchat-lint-command
                                   "" (concat (shell-quote-argument (expand-file-name invocation-name invocation-directory))
                                              " -Q --batch -l %s")))))
                       (superchat-lint-check
                        file (lambda (lines)
                               (delete-file file)
                               (let ((said (string-join lines "\n")))
                                 (cond ((null lines) (funcall on-done nil nil))
                                       ((string-match "^Lint: Not defined: \\(.*\\)$" said)
                                        (funcall on-done (mapcar #'intern (split-string (match-string 1 said))) nil))
                                       (t (message "Clean Emacs: %s" said)
                                          (funcall on-done nil (string-remove-prefix "Lint: " (car (last lines)))))))))))))
        (lambda () (when stop (funcall stop)) (delete-file file))))))

;;;; Age: how many runs since the person last looked at a skill.

(defvar superchat-skills-due-runs 100
  "A skill falls due for review after this many runs times its age.")

(defun superchat-skills--runs (since)
  "The runs begun after the time SINCE, (ID TAPE) each, oldest first; one
question of a package and text steered to a run are none."
  (superchat-tape-select
   (concat "SELECT id, tape FROM entry WHERE kind = 'user' AND at > ?"
           " AND json_extract(data, '$.ephemeral') IS NOT 1 AND json_extract(data, '$.steer') IS NOT 1 ORDER BY id")
   (list since)))

(defun superchat-skills--touched (dir runs since)
  "The ids of RUNS that used the skill DIR after SINCE: loaded or called one of
its tools, or read its SKILL.md."
  (let* ((tools (concat (replace-regexp-in-string "[^a-zA-Z0-9_-]" "_" (file-name-nondirectory dir)) "__"))
         (n (length tools)) (file (expand-file-name "SKILL.md" dir)))
    (delete-dups
     (cl-loop for (id tape) in
              (superchat-tape-select
               (concat "SELECT id, tape FROM entry WHERE at > ? AND ("
                       "(kind = 'tool' AND substr(json_extract(data, '$.name'), 1, ?) = ?)"
                       " OR (kind = 'event' AND json_extract(data, '$.type') = 'load' AND EXISTS"
                       " (SELECT 1 FROM json_each(data, '$.tools') t WHERE substr(t.value, 1, ?) = ?))"
                       " OR (kind = 'assistant' AND EXISTS (SELECT 1 FROM json_each(data, '$.calls') c"
                       " WHERE json_extract(c.value, '$.name') = 'read'"
                       " AND json_extract(c.value, '$.args.path') IN (?, ?)))) ORDER BY id")
               (list since n tools n tools file (abbreviate-file-name file)))
              for run = (cl-find-if (lambda (r) (and (equal (cadr r) tape) (< (car r) id))) runs :from-end t)
              when run collect (car run)))))

(defun superchat-skills--due (dir)
  "Nil, or when the skill DIR is due, (:age N :since TIME :count N :touched IDS).
The count starts when its SKILL.md or interface.eld last changed, which makes
its age one, or when the person last kept it."
  (let* ((last (car (last (superchat-skills--read-data (expand-file-name "review.eld" dir)))))
         (looked (or (plist-get last :at) 0))
         (changed (apply #'max (mapcar (lambda (name)
                                         (float-time (or (file-attribute-modification-time
                                                          (file-attributes (expand-file-name name dir)))
                                                         0)))
                                       '("SKILL.md" "interface.eld"))))
         (age (or (and (> looked changed) (plist-get last :age)) 1))
         (since (max looked changed))
         (runs (superchat-skills--runs since)))
    (when (>= (length runs) (* age superchat-skills-due-runs))
      (list :age age :since since :count (length runs) :touched (superchat-skills--touched dir runs since)))))

(defun superchat-skills--record (dir record)
  "Append RECORD, with the time now, to the review.eld of the skill DIR."
  (let ((file (expand-file-name "review.eld" dir)))
    (superchat-skills--write-data file (append (superchat-skills--read-data file)
                                               (list (append (list :at (float-time)) record))))))

;;;; The review: what code can tell, and what the model suggests.

(defun superchat-skills--all ()
  "The skill directories /learn writes to that hold a SKILL.md."
  (let ((root (expand-file-name "skills/" superchat-directory)))
    (and (file-directory-p root)
         (seq-filter (lambda (d) (file-exists-p (expand-file-name "SKILL.md" d)))
                     (directory-files root t "\\`[^.]")))))

(defun superchat-skills--text (dir)
  "The SKILL.md of the skill DIR."
  (with-temp-buffer (insert-file-contents (expand-file-name "SKILL.md" dir)) (buffer-string)))

(defun superchat-skills--entries (dir)
  "The entries of the interface.eld of the skill DIR."
  (superchat-skills--read-data (expand-file-name "interface.eld" dir)))

(defun superchat-skills--prefix (dir)
  "What the functions of the package of the skill DIR begin with."
  (concat (file-name-nondirectory dir) "-"))

(defun superchat-skills--findings (dir)
  "What a person should look at in the skill DIR, as (TEXT ACTION ARG) lists:
interface entries that repeat one another, a version that changed, its age."
  (let ((was (superchat-skills--old-version (superchat-skills--text dir)))
        (now (superchat-skills--version (superchat-skills--prefix dir)))
        (due (superchat-skills--due dir))
        out)
    (cl-loop for (e . rest) on (superchat-skills--entries dir)
             do (dolist (o rest)
                  (when (superchat-skills--same-entry-p e o)
                    (push (list (format "interface: %s does what %s does; d drops %s"
                                        (plist-get o :name) (plist-get e :name) (plist-get o :name))
                                'drop (plist-get o :name))
                          out))))
    (when (and was now (not (equal was now)))
      (push (list (format "version %s → %s: recheck its recipes; RET opens SKILL.md" was now) 'open nil) out))
    (when due
      (push (list (format "due: %d runs since %s, age %d, used in %s; k keeps, x retires, RET opens SKILL.md"
                          (plist-get due :count) (format-time-string "%F" (plist-get due :since)) (plist-get due :age)
                          (if-let* ((ids (plist-get due :touched)))
                              (format "%d (%s)" (length ids) (mapconcat (lambda (id) (format "#%d" id)) (take 10 ids) " "))
                            "none"))
                  'due nil)
            out))
    (nreverse (delete-dups out))))

(defun superchat-skills--missing (dir missing why)
  "The findings on the skill DIR of a clean Emacs: MISSING functions, or WHY not."
  (if why (list (list (concat "clean Emacs: not checked: " why) nil nil))
    (let ((rest missing) out)
      (dolist (e (superchat-skills--entries dir))
        (when-let* ((gone (seq-intersection missing (superchat-skills--calls (superchat-skills--forms (plist-get e :code))))))
          (setq rest (seq-difference rest gone))
          (push (list (format "clean Emacs: %s calls %s, not defined; d drops %s" (plist-get e :name)
                              (mapconcat #'symbol-name gone ", ") (plist-get e :name))
                      'drop (plist-get e :name))
                out)))
      (dolist (f rest)
        (push (list (format "clean Emacs: %s, in SKILL.md, is not defined; RET opens SKILL.md" f) 'open nil) out))
      (nreverse out))))

(defun superchat-skills-dream (_scope)
  "The text dreaming sends when a skill needs a look, once a day, or nil."
  (let ((n (seq-count #'superchat-skills--findings (superchat-skills--all)))
        (mark (expand-file-name "skills/.reviewed" superchat-directory))
        (today (format-time-string "%F")))
    (when (and (> n 0) (not (equal (superchat-skills--read-data mark) today)))
      (superchat-skills--write-data mark today)
      (format "%d skill(s) to review: /skills review" n))))

(add-hook 'superchat-timer-dream-functions #'superchat-skills-dream)

(defvar-keymap superchat-skills-review-mode-map
  "d" #'superchat-skills-act "RET" #'superchat-skills-act
  "k" #'superchat-skills-keep "x" #'superchat-skills-retire
  "g" #'superchat-skills-review "q" #'quit-window)

(define-derived-mode superchat-skills-review-mode special-mode "Superchat-Review"
  "What to look at in the skills /learn made; the keys act on the line at point."
  (setq header-line-format " d drop the entry   k keep   x retire   RET act on the line   g refresh   q quit"))

(defvar-local superchat-skills--stop nil "Stops the clean Emacs this review waits for.")

(defun superchat-skills--stop-check ()
  "Stop the clean Emacs this review waits for."
  (when superchat-skills--stop (funcall superchat-skills--stop)))

(defun superchat-skills-act ()
  "Drop the interface entry, or open the SKILL.md, of this line."
  (interactive)
  (pcase-let ((`(,dir ,action ,arg) (get-text-property (line-beginning-position) 'superchat-skills-finding)))
    (pcase action
      ('drop (superchat-skills--write-data
              (expand-file-name "interface.eld" dir)
              (seq-remove (lambda (e) (equal (plist-get e :name) arg)) (superchat-skills--entries dir)))
             (message "Dropped %s from the skill %s" arg (file-name-nondirectory dir))
             (superchat-skills-review))
      ((or 'open 'due) (find-file (expand-file-name "SKILL.md" dir)))
      (_ (user-error "Nothing to do on this line")))))

(defun superchat-skills--due-here ()
  "The directory of the skill whose due line point is on."
  (pcase (get-text-property (line-beginning-position) 'superchat-skills-finding)
    (`(,dir due . ,_) dir)
    (_ (user-error "No skill is due on this line"))))

(defun superchat-skills--say (text)
  "Put TEXT in place of the line at point."
  (let ((inhibit-read-only t))
    (delete-region (line-beginning-position) (line-end-position))
    (insert "  " text)))

(defun superchat-skills-keep ()
  "Keep the skill due on this line; its age grows only when a run used it."
  (interactive)
  (let* ((dir (superchat-skills--due-here)) (due (superchat-skills--due dir)) (used (plist-get due :touched))
         (age (+ (or (plist-get due :age) 1) (if used 1 0))))
    (superchat-skills--record dir (list :age age :runs used))
    (superchat-skills--say (format "kept, age %d" age))
    (message "Kept %s: due again after %d runs" (file-name-nondirectory dir) (* age superchat-skills-due-runs))))

(defun superchat-skills-retire ()
  "Move the skill due on this line aside, where no conversation finds it."
  (interactive)
  (let* ((dir (superchat-skills--due-here)) (name (file-name-nondirectory dir))
         (to (expand-file-name (concat "skills/.retired/" name) superchat-directory))
         (used (plist-get (superchat-skills--due dir) :touched)))
    (when (file-exists-p to) (user-error "%s exists: move it away first" to))
    (when (y-or-n-p (format "Retire %s? It moves to %s " name (abbreviate-file-name to)))
      (make-directory (file-name-directory to) t)
      (rename-file dir to)
      (superchat-skills--record to (list :retired t :runs used))
      (superchat-skills--say "retired")
      ;; Its other lines have nothing to act on any more.
      (save-excursion
        (goto-char (point-min))
        (while (not (eobp))
          (when (equal (car (get-text-property (line-beginning-position) 'superchat-skills-finding)) dir)
            (superchat-skills--say "(retired)"))
          (forward-line))))))

(defun superchat-skills--insert (dir findings)
  "Insert a line for each of FINDINGS on the skill DIR."
  (dolist (f findings)
    (insert (propertize (concat "  " (car f)) 'superchat-skills-finding (cons dir (cdr f))) "\n")))

(defun superchat-skills--check (dirs)
  "Check the skills DIRS in a clean Emacs, one after another, for this review."
  (when-let* ((dir (car dirs)) (buffer (current-buffer)))
    (cl-flet ((done (missing why)
                (with-current-buffer buffer
                  (save-excursion
                    (let ((inhibit-read-only t)
                          (at (text-property-any (point-min) (point-max) 'superchat-skills-checking dir)))
                      (goto-char at)
                      (delete-region at (line-beginning-position 2))
                      (when (file-directory-p dir) ; not retired meanwhile
                        (let ((found (superchat-skills--missing dir missing why)))
                          (superchat-skills--insert dir found)
                          (unless (or found (superchat-skills--findings dir)) (insert "  nothing found by code\n"))))))
                  (superchat-skills--check (cdr dirs)))))
      (if (not (file-directory-p dir)) (done nil nil)
        (when-let* ((stop (superchat-skills--probe
                           (superchat-skills--prefix dir)
                           (mapcan #'superchat-skills--forms
                                   (append (superchat-skills--blocks (superchat-skills--text dir))
                                           (mapcar (lambda (e) (plist-get e :code)) (superchat-skills--entries dir))))
                           #'done)))
          (setq superchat-skills--stop stop))))))

;;;###autoload
(defun superchat-skills-review ()
  "Show what to look at in the skills /learn made.  Code finds repeated
interface entries, changed versions, functions a clean Emacs does not define
and skills due for a look; a model with no tools suggests recipes that
overlap, which the person merges by hand or leaves."
  (interactive)
  (let ((skills (superchat-skills--all)) (buf (get-buffer-create "*superchat: skills review*")))
    (with-current-buffer buf
      (superchat-skills--stop-check)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (superchat-skills-review-mode)
        (add-hook 'kill-buffer-hook #'superchat-skills--stop-check nil t)
        (unless skills (insert "No skill made by /learn.\n"))
        (dolist (dir skills)
          (insert (propertize (file-name-nondirectory dir) 'face 'bold) "\n")
          (superchat-skills--insert dir (superchat-skills--findings dir))
          (insert (propertize "  checking in a clean Emacs...\n" 'superchat-skills-checking dir)))
        (when skills (insert "\nSuggested by the model, to check:\n  asking...\n")))
      (goto-char (point-min))
      (superchat-skills--check skills))
    (pop-to-buffer buf)
    (when skills
      (superchat-run
       (superchat-tape-new-name)
       (concat "Below are skills, each a SKILL.md of Emacs Lisp recipes. List recipes that do the same "
               "thing or overlap enough to merge into one, one line each: the skill, the two section "
               "titles, and why. Write `none` when there are none. Do not write code.\n\n"
               (mapconcat #'superchat-skills--text skills "\n\n"))
       :ephemeral t :tools 'none
       :on-done (lambda (run)
                  (when (buffer-live-p buf)
                    (with-current-buffer buf
                      (let ((inhibit-read-only t))
                        (goto-char (point-max))
                        (when (search-backward "  asking...\n" nil t)
                          (replace-match
                           (concat (replace-regexp-in-string
                                    "^" "  " (string-trim (or (plist-get run :text)
                                                              (format "failed: %s" (plist-get run :error)))))
                                   "\n")
                           t t))))))))))

(provide 'superchat-skills)
;;; superchat-skills.el ends here
