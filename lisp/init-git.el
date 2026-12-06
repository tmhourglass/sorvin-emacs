;;; init-git.el --- git 相关 -*- lexical-binding: t; -*-

;;; Code:

(use-package magit
  :ensure t
  :bind (("C-c g" . magit-status)
         ("C-c G" . magit-dispatch))
  :init
  (setq magit-display-buffer-function #'magit-display-buffer-same-window-except-diff-v1
        magit-diff-refine-hunk 'all
        magit-save-repository-buffers 'dontask
        git-commit-summary-max-length 72))

;; 左侧边栏显示未提交改动
(use-package diff-hl
  :ensure t
  :hook ((prog-mode    . diff-hl-mode)
         (conf-mode    . diff-hl-mode)
         (markdown-mode . diff-hl-mode)
         (dired-mode   . diff-hl-dired-mode)
         (magit-post-refresh . diff-hl-magit-post-refresh))
  :init
  (setq diff-hl-side 'right
        diff-hl-update-async t))

(provide 'init-git)
;;; init-git.el ends here