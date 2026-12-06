;;; init-tools.el --- dired、ibuffer 等日常工具 -*- lexical-binding: t; -*-

;;; Code:

(use-package dired
  :ensure nil
  :commands dired
  :hook (dired-mode . dired-hide-details-mode)
  :init
  ;; macOS 是 BSD ls，不要加 --group-directories-first
  (setq dired-listing-switches "-alh"
        dired-dwim-target t
        dired-recursive-copies 'always
        dired-recursive-deletes 'always
        dired-kill-when-opening-new-dired-buffer t
        dired-hide-details-hide-symlink-targets nil))

(use-package dired-x
  :ensure nil
  :after dired
  :init
  (setq dired-omit-verbose nil))

;;; buffer 列表
(use-package ibuffer
  :ensure nil
  :bind (("C-x C-b" . ibuffer)))

;;; 有用的零碎按键
(global-set-key (kbd "C-c W") #'delete-trailing-whitespace)
(global-set-key (kbd "C-x C-j") #'dired-jump)

(provide 'init-tools)
;;; init-tools.el ends here