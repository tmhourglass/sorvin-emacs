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
        ;; nil = 全部展开。'content 会把正文折起来，用 evil 的 j/k 往下走时
        ;; 光标落进看不见的折叠文本里，表现出来就是「光标没了」，
        ;; 必须按 TAB 展开才重新可见。想折叠用时按 TAB / za 手动折即可。
        org-startup-folded nil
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

;;; 折叠快捷键：evil 的 normal 状态把 TAB 绑成了 evil-jump-forward，
;;; 不处理的话在 org 里按 TAB 是"跳到上一个跳转点"，不会折叠标题。
;;; 这里用 buffer-local 的 state 键位（优先级高于全局 state map）把 TAB 还给 org。
(defun sorvin/org-evil-keys ()
  "在 org buffer 里恢复 TAB 的折叠语义。"
  (when (bound-and-true-p evil-mode)
    (evil-local-set-key 'normal (kbd "TAB") #'org-cycle)
    (evil-local-set-key 'normal (kbd "<tab>") #'org-cycle)
    (evil-local-set-key 'normal (kbd "S-TAB") #'org-shifttab)
    ;; vim 的 za：切换当前子树的折叠状态
    (evil-local-set-key 'normal (kbd "z a") #'org-cycle)))

(add-hook 'org-mode-hook #'sorvin/org-evil-keys)

(provide 'init-org)
;;; init-org.el ends here