;;; test-skills.el --- tests for superchat-skills -*- lexical-binding: t; -*-

;;; Code:

(require 'helper)
(require 'superchat-tape)
(require 'superchat-context)
(require 'superchat-skills)

(defmacro superchat-test-skills--with (&rest body)
  "Run BODY with a skill \"cal\" in DIR, under a directory of its own."
  (declare (indent 0))
  `(superchat-test-with-tape
     (let* ((superchat-directory (file-name-as-directory superchat-test--made))
            (dir (expand-file-name "skills/cal" superchat-directory)))
       (make-directory dir t)
       (superchat-test-skills--write dir "---\nname: cal\ndescription: Dates.\n---\n")
       (save-window-excursion
         (unwind-protect (progn ,@body)
           (when-let* ((b (get-buffer "*superchat: skills review*"))) (kill-buffer b)))))))

(defun superchat-test-skills--write (dir text)
  "Write TEXT as the SKILL.md of DIR, as if a while ago."
  (let ((file (expand-file-name "SKILL.md" dir)))
    (with-temp-file file (insert text))
    (set-file-times file (time-subtract nil 100))))

(defun superchat-test-skills--runs (n &rest data)
  "Append N runs, their user entries with DATA; the last one's id."
  (let (id) (dotimes (_ n id)
              (setq id (plist-get (superchat-tape-append "t" 'user "go" :data data :scope "/p/") :id)))))

(defmacro superchat-test-skills--review (&rest body)
  "Show the review, wait until it is complete, and run BODY in its buffer."
  (declare (indent 0))
  `(superchat-test-script (list '(:text "none") '(:text "none") '(:text "none"))
     (superchat-skills-review)
     (superchat-test-wait (lambda () (with-current-buffer "*superchat: skills review*"
                                       (not (string-match-p "asking\\.\\.\\.\\|checking in" (buffer-string)))))
                          20)
     (with-current-buffer "*superchat: skills review*" (goto-char (point-min)) ,@body)))

(defun superchat-test-skills--probe (prefix forms)
  "What the probe of PREFIX and FORMS gives: (MISSING WHY)."
  (let (got)
    (superchat-skills--probe prefix forms (lambda (&rest r) (setq got (or r '(nil nil)))))
    (superchat-test-wait (lambda () got) 20)
    got))

(ert-deftest superchat-skills-the-calls-of-a-form ()
  (should (equal (superchat-skills--calls
                  '((let ((x (f 1)) y) (g x '(h 2)) (cond ((i) (j))) `(k . l)) "s"))
                 '(let f g cond i j \` k)))
  (should-not (superchat-skills--calls '(x 1 (quote (a b))))))

(ert-deftest superchat-skills-a-clean-emacs-tells-what-is-not-defined ()
  (superchat-test-with-tape
    (let* ((dir superchat-test--made) (load-path (cons dir load-path))
           (two (expand-file-name "sctestlib-two.el" dir)))
      (with-temp-file (expand-file-name "sctestlib.el" dir)
        (insert ";;; -*- lexical-binding: t; -*-\n(defun sctestlib-one () 1)\n(provide 'sctestlib)\n"))
      (with-temp-file two
        (insert ";;; -*- lexical-binding: t; -*-\n(defun sctestlib-other () 2)\n(provide 'sctestlib-two)\n"))
      (unwind-protect
          (progn
            (load "sctestlib" nil t) (load "sctestlib-two" nil t)
            (defalias 'sctestlib-here (lambda () 3))
            ;; Other packages' functions are not looked for; nothing to look for starts nothing.
            (cl-letf (((symbol-function 'superchat-lint-check) (lambda (&rest _) (error "Started"))))
              (should (equal (superchat-test-skills--probe "sctestlib-" '((other-call 1))) '(nil nil))))
            ;; Nothing of the skill runs: the argument would signal.
            (should (equal (superchat-test-skills--probe
                            "sctestlib-" '((sctestlib-one (error "ran")) (sctestlib-other)))
                           '(nil nil)))
            ;; One only this Emacs has, and one an upgrade took away with its file.
            (delete-file two)
            (should (equal (superchat-test-skills--probe
                            "sctestlib-" '((progn (sctestlib-one) (sctestlib-here)) (sctestlib-other)))
                           '((sctestlib-here sctestlib-other) nil)))
            ;; What cannot be told is not a pass.
            (pcase-let ((`(,missing ,why) (superchat-test-skills--probe
                                           "sctestlib-" '((require 'sctestlib-gone) (sctestlib-one)))))
              (should-not missing)
              (should (stringp why)))
            (let ((superchat-lint-seconds 0))
              (should (string-search "stopped after"
                                     (cadr (superchat-test-skills--probe "sctestlib-" '((sctestlib-one)))))))
            (should-not (directory-files temporary-file-directory nil "superchat-skill-")))
        (dolist (f '(sctestlib-one sctestlib-other sctestlib-here)) (fmakunbound f))
        (setq features (seq-difference features '(sctestlib sctestlib-two)))))))

(ert-deftest superchat-skills-review-finds-repeats-and-dreaming-says-so-once-a-day ()
  (superchat-test-skills--with
    (should-not (superchat-skills-dream "/p/"))
    (superchat-skills--write-data
     (expand-file-name "interface.eld" dir)
     '((:name "leap" :code "(calendar-leap-year-p year)")
       (:name "leap_2" :code "(progn (require 'calendar) (calendar-leap-year-p year))")
       (:name "day" :code "(calendar-day-name date)")))
    (should (equal (mapcar #'cdr (superchat-skills--findings dir)) '((drop "leap_2"))))
    (should (equal (superchat-skills-dream "/p/") "1 skill(s) to review: /skills review"))
    (should-not (superchat-skills-dream "/q/"))
    (superchat-test-skills--review
      (should (string-search "  none" (buffer-string)))
      (search-forward "leap_2 does what leap does")
      (superchat-skills-act))
    (superchat-test-skills--review
      (should (string-search "nothing found by code" (buffer-string))))
    (should (equal (mapcar (lambda (e) (plist-get e :name)) (superchat-skills--entries dir)) '("leap" "day")))))

(ert-deftest superchat-skills-review-names-what-a-clean-emacs-does-not-define ()
  (superchat-test-skills--with
    (superchat-test-skills--write dir "---\nname: cal\n---\n```elisp\n(cal-lost 1)\n(cal-gone 2)\n```\n")
    (superchat-skills--write-data (expand-file-name "interface.eld" dir)
                                  '((:name "gone" :code "(cal-gone x)") (:name "fine" :code "(list x)")))
    (superchat-test-skills--review
      (should (string-search "  clean Emacs: gone calls cal-gone, not defined; d drops gone\n  clean Emacs: cal-lost, in SKILL.md, is not defined; RET opens SKILL.md\n"
                             (buffer-string)))
      (should-not (string-search "nothing found by code" (buffer-string)))
      (search-forward "d drops gone")
      (superchat-skills-act))
    (should (equal (mapcar (lambda (e) (plist-get e :name)) (superchat-skills--entries dir)) '("fine")))
    ;; Closing the review stops the check.
    (superchat-test-script (list '(:text "none"))
      (superchat-skills-review)
      (kill-buffer "*superchat: skills review*"))
    (should-not (directory-files temporary-file-directory nil "superchat-skill-"))))

(ert-deftest superchat-skills-fall-due-by-runs-and-are-kept ()
  (superchat-test-skills--with
    (let ((superchat-skills-due-runs 3))
      (superchat-test-skills--runs 2)
      (superchat-test-skills--runs 5 :ephemeral t)
      (superchat-test-skills--runs 5 :steer t)
      (should-not (superchat-skills--findings dir))
      (superchat-test-skills--runs 1)
      (should (string-match-p "\\`due: 3 runs since [-0-9]+, age 1, used in none; k keeps, x retires, RET opens SKILL.md\\'"
                              (caar (superchat-skills--findings dir))))
      (should (superchat-skills-dream "/p/"))
      ;; Only looking changes nothing.
      (superchat-test-skills--review
        (should-not (file-exists-p (expand-file-name "review.eld" dir)))
        (should-error (superchat-skills-keep) :type 'user-error)
        (search-forward "due: ")
        (superchat-skills-keep)
        (should (string-search "\n  kept, age 1\n" (buffer-string))))
      (pcase-let ((`(,record) (superchat-skills--read-data (expand-file-name "review.eld" dir))))
        (should (equal (cddr record) '(:age 1 :runs nil))))
      ;; Used by a run that called its tool, it is asked about half as often.
      (should-not (superchat-skills--due dir))
      (let ((used (superchat-test-skills--runs 1)))
        (superchat-tape-append "t" 'tool "x" :data '(:call-id "c" :name "cal__leap"))
        (superchat-test-skills--runs 2)
        (should (equal (plist-get (superchat-skills--due dir) :touched) (list used)))
        (superchat-test-skills--review
          (search-forward (format "used in 1 (#%d)" used))
          (superchat-skills-keep)
          (should (string-search "kept, age 2" (buffer-string)))))
      (superchat-test-skills--runs 5)
      (should-not (superchat-skills--due dir))
      (superchat-test-skills--runs 1)
      (should (= (plist-get (superchat-skills--due dir) :age) 2))
      ;; Loading its tools and reading its file count as use too.
      (superchat-tape-append "t" 'event "Loaded" :data '(:type "load" :tools ("other__x" "cal__leap")))
      (should (= (length (plist-get (superchat-skills--due dir) :touched)) 1))
      (superchat-test-skills--runs 1)
      (superchat-tape-append "t" 'assistant "" :data `(:calls ((:id "r" :name "read" :args (:path ,(expand-file-name "SKILL.md" dir))))))
      (should (= (length (plist-get (superchat-skills--due dir) :touched)) 2))
      ;; A change of the skill starts again at age one.
      (set-file-times (expand-file-name "SKILL.md" dir) (time-add nil 100))
      (should-not (superchat-skills--due dir)))))

(ert-deftest superchat-skills-a-retired-skill-is-out-of-reach ()
  (superchat-test-skills--with
    (let ((superchat-skills-due-runs 1) (aside (expand-file-name "skills/.retired/cal" superchat-directory)))
      (superchat-test-skills--runs 1)
      (should (string-search "Dates." (superchat-context-system "t")))
      (superchat-test-skills--review
        (search-forward "due: ")
        (cl-letf (((symbol-function 'y-or-n-p) #'ignore)) (superchat-skills-retire))
        (should (file-directory-p dir))
        (make-directory aside t)
        (should-error (superchat-skills-retire) :type 'user-error)
        (delete-directory aside)
        (cl-letf (((symbol-function 'y-or-n-p) #'always)) (superchat-skills-retire))
        (should (string-search "\n  retired\n" (buffer-string))))
      (should-not (file-exists-p dir))
      (should (plist-get (car (superchat-skills--read-data (expand-file-name "review.eld" aside))) :retired))
      (should-not (string-search "Dates." (superchat-context-system "t")))
      (should-not (superchat-skills--all)))))

(provide 'test-skills)
;;; test-skills.el ends here
