;;; init-basic.el --- 基础编辑行为 -*- lexical-binding: t; -*-

;;; Commentary:
;; 编码、备份存放、交互习惯、会话记忆。这里不装任何第三方包。

;;; Code:

;;; 编码
(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8)
(setq-default buffer-file-coding-system 'utf-8-unix)
(setq-default indent-tabs-mode nil
              tab-width 4
              fill-column 100)

;;; 备份 / 自动保存统一收进 var/，不污染工作目录
(defconst sorvin-var-dir (expand-file-name "var" user-emacs-directory))
(defconst sorvin-backup-dir (expand-file-name "backups" sorvin-var-dir))
(defconst sorvin-autosave-dir (expand-file-name "auto-save" sorvin-var-dir))
(defconst sorvin-autosave-list-dir (expand-file-name "auto-save-list" sorvin-var-dir))

(dolist (dir (list sorvin-var-dir sorvin-backup-dir
                   sorvin-autosave-dir sorvin-autosave-list-dir))
  (unless (file-exists-p dir) (make-directory dir t)))

(setq backup-directory-alist `(("." . ,sorvin-backup-dir))
      auto-save-file-name-transforms `((".*" ,sorvin-autosave-dir t))
      auto-save-list-file-prefix (expand-file-name ".saves-" sorvin-autosave-list-dir)
      create-lockfiles nil
      backup-by-copying t
      delete-old-versions t
      kept-new-versions 6
      kept-old-versions 2
      version-control t)

;; 会话状态同样收进 var/，不散落在配置根目录
(setq savehist-file (expand-file-name "savehist" sorvin-var-dir)
      recentf-save-file (expand-file-name "recentf" sorvin-var-dir)
      save-place-file (expand-file-name "places" sorvin-var-dir)
      bookmark-default-file (expand-file-name "bookmarks" sorvin-var-dir)
      ;; 书签一改动就落盘，免得崩溃丢掉刚记的位置
      bookmark-save-flag 1
      ;; project.el 默认往配置根目录写一个 projects 文件，挪进 var/
      project-list-file (expand-file-name "projects" sorvin-var-dir))

;;; 交互习惯
(setq ring-bell-function 'ignore
      confirm-kill-processes nil
      mouse-yank-at-point t
      scroll-margin 2
      scroll-conservatively 101
      scroll-preserve-screen-position t
      next-screen-context-lines 4
      sentence-end-double-space nil
      help-window-select t
      enable-recursive-minibuffers t
      read-process-output-max (* 1024 1024)
      process-connection-type nil
      minibuffer-prompt-properties
      '(read-only t cursor-intangible t face minibuffer-prompt))

(fset 'yes-or-no-p 'y-or-n-p)

(column-number-mode 1)
(size-indication-mode 1)
(delete-selection-mode 1)
(electric-pair-mode 1)
(repeat-mode 1)
(blink-cursor-mode -1)

;;; 文件跟随磁盘变化
(global-auto-revert-mode 1)
(setq global-auto-revert-non-file-buffers t
      auto-revert-verbose nil)

;;; 记住位置与历史
(save-place-mode 1)
(savehist-mode 1)
(setq history-length 300
      history-delete-duplicates t)

(recentf-mode 1)
(setq recentf-max-saved-items 200
      recentf-auto-cleanup 'never)

;;; 同名文件加目录前缀，避免 test.py 打架
(setq uniquify-buffer-name-style 'forward
      uniquify-separator "/"
      uniquify-after-kill-buffer-p t)

;;; 平滑滚动（只在图形界面生效）
(when (display-graphic-p)
  (pixel-scroll-precision-mode 1))

;;; 编译输出
(setq compilation-scroll-output 'first-error
      compilation-window-height nil)

(provide 'init-basic)
;;; init-basic.el ends here