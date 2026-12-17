;;; init-org.el --- org-mode 显示与编辑优化 -*- lexical-binding: t; -*-

;; 只放显示和编辑上的调整：折叠、缩进、源码块、表格、标题样式。
;; 工作流（状态机、议程视图、捕获模板、refile、归档、时钟）一律不加。

;;; Code:

(use-package org
  :ensure nil
  :mode ("\\.org\\'" . org-mode)
  :bind (("C-c a" . org-agenda)
         ("C-c c" . org-capture)
         ("C-c l" . org-store-link))
  :init
  (setq org-directory (expand-file-name "~/org-notes/")
        org-default-notes-file (expand-file-name "notes.org" org-directory)

        org-startup-indented t
        ;; nil = 全部展开。'content 会折起正文，用 evil 的 j/k 往下走时
        ;; 光标落进看不见的折叠文本里，表现出来就是「光标没了」。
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
        org-catch-invisible-edits 'show
        org-support-shift-select t
        org-deadline-warning-days 7
        org-time-stamp-rounding-minutes '(1 1))

  :config
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t)
     (python . t)
     (sql . t)
     (shell . t)
     (js . t)))

  ;; agenda 的行高亮，以及标签列随窗口宽度重排
  (add-hook 'org-agenda-mode-hook #'hl-line-mode)
  (add-hook 'org-agenda-mode-hook
            (lambda () (add-hook 'window-configuration-change-hook
                                 #'org-agenda-align-tags nil t)))

  ;; C-M-<up> 跳到上一层元素（段落 / 列表 / 表格之间移动）
  (define-key org-mode-map (kbd "C-M-<up>") #'org-up-element))

;;; 标题星号换成实心圆点，表格画框线，列表项目符号美化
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

;;; evil 的 normal 状态把 TAB 绑给了 evil-jump-forward，org 里按 TAB 不折叠。
;;; 用 buffer-local 的 state 键位（优先于全局 state map）把 TAB 还给 org。
;;;
;;; 同理 >> / << 在 evil 里是「整行加缩进」，但 org 的层级由星号决定，
;;; 缩进对标题没有任何作用（还会把标题行怼到右边）。
;;; 这里改成升降整棵子树，等价于原生 M-<right> / M-<left>。
(defun sorvin/org-evil-keys ()
  (when (bound-and-true-p evil-mode)
    (evil-local-set-key 'normal (kbd "TAB") #'org-cycle)
    (evil-local-set-key 'normal (kbd "<tab>") #'org-cycle)
    (evil-local-set-key 'normal (kbd "S-TAB") #'org-shifttab)
    (evil-local-set-key 'normal (kbd "z a") #'org-cycle)
    (evil-local-set-key 'normal (kbd ">>") #'org-demote-subtree)
    (evil-local-set-key 'normal (kbd "<<") #'org-promote-subtree)
    ;; 在标题之间跳：]= 往后、[= 往前，h 是标题，u 是上一层
    (evil-local-set-key 'normal (kbd "]]") #'org-forward-heading-same-level)
    (evil-local-set-key 'normal (kbd "[[") #'org-backward-heading-same-level)
    (evil-local-set-key 'normal (kbd "]h") #'org-next-visible-heading)
    (evil-local-set-key 'normal (kbd "[h") #'org-previous-visible-heading)
    (evil-local-set-key 'normal (kbd "[u") #'org-up-heading-safe)))

(add-hook 'org-mode-hook #'sorvin/org-evil-keys)

(provide 'init-org)
;;; init-org.el ends here
