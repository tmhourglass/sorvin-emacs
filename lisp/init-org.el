;;; init-org.el --- org-mode 与笔记 -*- lexical-binding: t; -*-

;;; Code:

(defconst sorvin/org-dir (expand-file-name "~/org")
  "org 文件主目录。")

(unless (file-exists-p sorvin/org-dir)
  (make-directory sorvin/org-dir t))

(use-package org
  :ensure nil
  :mode ("\\.org\\'" . org-mode)
  :bind (("C-c a" . org-agenda)
         ("C-c c" . org-capture))
  :init
  (setq org-directory sorvin/org-dir
        org-default-notes-file (expand-file-name "inbox.org" sorvin/org-dir)
        org-agenda-files (list sorvin/org-dir)
        org-agenda-start-on-weekday nil
        org-agenda-span 7
        org-log-done 'time
        org-log-into-drawer t
        org-startup-indented t
        org-startup-folded 'content
        org-hide-emphasis-markers t
        org-return-follows-link t
        org-adapt-indentation nil
        org-ellipsis " ▾"
        org-image-actual-width nil
        org-src-fontify-natively t
        org-src-tab-acts-natively t
        org-src-preserve-indentation t
        org-confirm-babel-evaluate nil
        org-capture-templates
        '(("t" "待办" entry (file+headline "" "Tasks")
           "* TODO %?\n  %U\n")
          ("n" "笔记" entry (file+headline "" "Notes")
           "* %? :note:\n  %U\n  %i\n")
          ("j" "日志" entry (file+olp+datetree "journal.org")
           "* %U %?\n")))
  :config
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t)
     (python . t)
     (sql . t)
     (shell . t)
     (js . t))))

;;; 视觉增强：标题、表格、列表、代码块一次性变干净
(use-package org-modern
  :ensure t
  :hook ((org-mode . org-modern-mode)
         (org-agenda-finalize . org-modern-agenda))
  :init
  (setq org-modern-star 'replace
        org-modern-table-vertical 1
        org-modern-table-horizontal 0.2
        org-modern-list '((43 . "•") (45 . "–") (42 . "◦"))
        org-modern-todo t
        org-modern-tag t
        org-modern-block-fringe nil))

(provide 'init-org)
;;; init-org.el ends here