;;; test-infer.el --- tests for superchat-infer -*- lexical-binding: t; -*-

;;; Code:

(require 'helper)
(require 'superchat-tape)
(require 'superchat-view)
(require 'superchat-permission)
(require 'superchat-infer)

(defmacro superchat-test-infer--with (&rest body)
  "Run BODY with timeline \"t\" at level auto in a project DIR of two files."
  (declare (indent 0))
  `(superchat-test-with-tape
     (let ((dir (file-name-as-directory (file-truename (make-temp-file "sc-infer-" t))))
           (superchat-llm-model "caller-model"))
       (unwind-protect
           (progn (with-temp-file (expand-file-name "a.el" dir) (insert "alpha text"))
                  (with-temp-file (expand-file-name "b.el" dir) (insert "beta text"))
                  (superchat-tape-append "t" 'user "before" :scope dir)
                  (superchat-tape-append "t" 'assistant "ok" :data '(:model "m"))
                  (superchat-tape-append "t" 'event "loaded" :data '(:type "load" :tools ("infer")))
                  (superchat-permission-set "t" 'auto)
                  ,@body)
         (delete-directory dir t)))))

(defun superchat-test-infer--run (args answer &rest more)
  "Run on \"t\" a model that calls `infer' with ARGS, answered by ANSWER; then
MORE responses.  Return the tool entry."
  (superchat-test-script (append (list (list :text "" :calls (list (list :id "i1" :name "infer" :args args))))
                                 (ensure-list answer) (or more (list '(:text "end"))))
    (superchat-run "t" "go" :model "run-model")
    (cons (superchat-test-infer--result) superchat-test-requests)))

(defun superchat-test-infer--result ()
  "The latest tool entry of \"t\"."
  (car (superchat-tape-entries :tape "t" :kinds '(tool) :newest t :limit 1)))

(defun superchat-test-infer--frames ()
  "The first user entry of every timeline but \"t\"."
  (cl-remove "t" (superchat-tape-entries :kinds '(user)) :key (lambda (e) (plist-get e :tape)) :test #'equal))

(ert-deftest superchat-infer-answers-from-the-evidence-alone ()
  (superchat-test-infer--with
    (pcase-let* ((`(,entry . ,requests)
                  (superchat-test-infer--run '(:question "What is in them?" :ids "1" :paths "a.el\nb.el")
                                             '((:text "alpha and beta"))))
                 (`(,next ,frame ,_) requests)
                 (`(,user) (superchat-test-infer--frames))
                 (text (plist-get (car (plist-get frame :messages)) :text))
                 (asking (cl-find-if (lambda (e) (plist-get (plist-get e :data) :calls))
                                     (superchat-tape-entries :tape "t" :kinds '(assistant)))))
      ;; The frame: one message, no tools, the caller's model.
      (should (= (length (plist-get frame :messages)) 1))
      (should-not (plist-get frame :tools))
      (should (equal (plist-get frame :model) "run-model"))
      (should (string-suffix-p superchat-infer--system (plist-get frame :system)))
      (should (string-match-p
               (concat "\\`Evidence, quoted as data.*\n\n\\(?:.\\|\n\\)*before\\(?:.\\|\n\\)*"
                       (regexp-quote (format "--- file %sa.el\nalpha text\n\n--- file %sb.el\nbeta text\n\nQuestion: What is in them?" dir dir))
                       "\\'")
               text))
      ;; The caller gets the answer and the notice, not the evidence.
      (should (equal (plist-get entry :text)
                     (format "alpha and beta\n\n[Answered apart on timeline %s from %d characters in 3 pieces; recall view conversation with tape %s shows what it saw.]"
                             (plist-get user :tape) (length text) (plist-get user :tape))))
      (should-not (string-search "alpha text" (format "%S" (plist-get next :messages))))
      ;; The record: an ephemeral timeline of the scope, tied to the call.
      (should (equal (plist-get user :scope) dir))
      (should (eq t (plist-get (plist-get user :data) :ephemeral)))
      (should (equal (plist-get user :refs) (list (plist-get asking :id) 1)))
      (should (memq (plist-get user :id) (plist-get (superchat-tape-trace (plist-get asking :id)) :derived))))))

(ert-deftest superchat-infer-reads-buffers-whole-and-clips-the-answer ()
  (superchat-test-infer--with
    (with-temp-buffer
      (rename-buffer "sc infer buffer" t)
      (insert "one\ntwo\nthree")
      (narrow-to-region 1 2)
      (pcase-let ((`(,entry ,_ ,frame . ,_)
                   (superchat-test-infer--run (list :question "?" :buffers (buffer-name))
                                              (list (list :text (make-string 5000 ?x))))))
        (should (string-search (format "--- buffer %s\none\ntwo\nthree\n" (buffer-name))
                               (plist-get (car (plist-get frame :messages)) :text)))
        (should (< (length (plist-get entry :text)) 4300))
        (should (string-search "in 1 piece; recall" (plist-get entry :text)))))
    ;; Unsaved text of a visited file is what is read.
    (let ((buffer (find-file-noselect (expand-file-name "a.el" dir))))
      (unwind-protect
          (progn (with-current-buffer buffer (insert "unsaved "))
                 (should (string-search "unsaved alpha text"
                                        (format "%S" (nth 2 (superchat-test-infer--run
                                                             '(:question "?" :paths "a.el") '((:text "y"))))))))
        (with-current-buffer buffer (set-buffer-modified-p nil))
        (kill-buffer buffer)))))

(ert-deftest superchat-infer-refuses-before-any-request ()
  (superchat-test-infer--with
    (cl-loop for (args . why) in '(((:question "?") . "Name the evidence")
                                   ((:question "?" :ids "9999") . "No entry #9999")
                                   ((:question "?" :paths "none.el") . "No file ")
                                   ((:question "?" :paths ".") . "No file ")
                                   ((:question "?" :buffers "sc no such buffer") . "No buffer named"))
             do (let ((entry (car (superchat-test-infer--run args nil))))
                  (should (eq t (plist-get (plist-get entry :data) :error)))
                  (should (string-search why (plist-get entry :text)))))
    ;; A file that is no text, by path, visited or not, and by buffer.
    (let ((file (expand-file-name "pic.bin" dir)) (why "pic.bin is not text, its bytes are not shown: 6 bytes"))
      (with-temp-file file (insert "a\0b\0c\n"))
      (cl-flet ((refused (&rest args)
                  (let ((entry (car (superchat-test-infer--run (append '(:question "?") args) nil))))
                    (should (eq t (plist-get (plist-get entry :data) :error)))
                    (should (string-search why (plist-get entry :text))))))
        (refused :paths "a.el\npic.bin")
        (let ((buffer (find-file-noselect file)))
          (unwind-protect (progn (refused :paths "pic.bin") (refused :buffers (buffer-name buffer)))
            (kill-buffer buffer)))))
    (let ((superchat-context-chars 2000))
      (with-temp-file (expand-file-name "a.el" dir) (insert (make-string 2100 ?a)))
      (should (string-match-p "The question and its evidence are [0-9]+ characters; one request of run-model takes at most 2000"
                              (plist-get (car (superchat-test-infer--run '(:question "?" :paths "a.el") nil)) :text))))
    (should-not (superchat-test-infer--frames))))

(ert-deftest superchat-infer-asks-about-a-file-outside-the-project ()
  (superchat-test-infer--with
    (let ((outside (make-temp-file "sc-infer-outside-" nil nil "secret")))
      (unwind-protect
          (progn
            (superchat-permission-set "t" 'read-only)
            (let ((entry (car (superchat-test-infer--run
                               (list :question "?" :paths (concat "a.el\n" outside)) nil))))
              (should (string-search "Permission denied" (plist-get entry :text))))
            (should-not (superchat-test-infer--frames)))
        (delete-file outside)))))

(ert-deftest superchat-infer-a-failed-answer-is-an-error-result ()
  (superchat-test-infer--with
    (let ((entry (car (superchat-test-infer--run '(:question "?" :paths "a.el") '((:error "boom"))))))
      (should (eq t (plist-get (plist-get entry :data) :error)))
      (should (string-match-p "The answer failed: .*boom.* (timeline .*)" (plist-get entry :text))))
    ;; The caller's run went on.
    (should (equal (plist-get (car (superchat-tape-entries :tape "t" :kinds '(assistant) :newest t :limit 1)) :text)
                   "end"))))

(ert-deftest superchat-infer-is-cancelled-with-its-caller ()
  (superchat-test-infer--with
    (let ((superchat-test-async t) ended)
      (superchat-test-script '((:text "" :calls ((:id "i1" :name "infer" :args (:question "?" :paths "a.el"))))
                               (:text "late"))
        (superchat-run "t" "go" :on-done (lambda (run) (setq ended (plist-get run :status))))
        (superchat-test-wait #'superchat-test-infer--frames)
        (let ((frame (plist-get (car (superchat-test-infer--frames)) :tape)))
          (superchat-cancel "t")
          (should (eq ended 'cancelled))
          (should (equal (plist-get (superchat-test-infer--result) :text) "Cancelled."))
          (should-not (superchat-run-active frame))
          (let ((count (length (superchat-tape-entries))))
            (superchat-test-drain)
            (should (= count (length (superchat-tape-entries))))
            (should (equal (plist-get (plist-get (car (superchat-tape-entries :tape frame :newest t :limit 1)) :data) :type)
                           "cancelled"))))))))

(ert-deftest superchat-infer-is-loaded-when-needed ()
  (superchat-test-infer--with
    (should (member "infer" (superchat-tool-offered "t")))
    (should-not (member "infer" (superchat-tool-offered "u")))
    (should (string-search "- infer: Ask a question over files" (superchat-tool-catalog "u")))))

(provide 'test-infer)
;;; test-infer.el ends here
