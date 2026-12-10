;;; init-tools.el --- dired、ibuffer 等日常工具 -*- lexical-binding: t; -*-

;;; Code:

;;; 重启 Emacs：改了 early-init / 字体之类只能重启才生效的东西用
(use-package restart-emacs
  :ensure t
  :defer t)

(use-package dired
  :ensure nil
  :commands dired
  :hook (dired-mode . diredfl-mode)      ; 权限位、大小、时间、文件名分别上色
  :init
  ;; macOS 是 BSD ls，不要加 --group-directories-first
  ;; -F：目录末尾 /、软链 @、可执行 *，扫一眼就知道是什么
  (setq dired-listing-switches "-alhF"
        dired-dwim-target t
        dired-recursive-copies 'always
        dired-recursive-deletes 'always
        dired-kill-when-opening-new-dired-buffer t
        dired-auto-revert-buffer t       ; 再进目录时自动刷新，不用手动 g
        dired-hide-details-hide-symlink-targets nil))

;; 默认显示完整信息（权限/大小/时间）；想只看文件名，用 dired-hide-details-mode 切
(use-package diredfl
  :ensure t
  :after dired)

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

;;; 在 Finder 里看当前 buffer
(defun sorvin/reveal-in-finder ()
  "在 Finder 里打开当前 buffer 所在的目录。
dired buffer 打开它自己的目录；其余 buffer 用 default-directory 兜底，
所以即使是没有文件的 buffer（*scratch*、终端）也能定位到当前目录。"
  (interactive)
  (unless (eq system-type 'darwin)
    (user-error "这个命令只在 macOS 上有意义"))
  (let ((dir (if buffer-file-name
                 (file-name-directory buffer-file-name)
               default-directory)))
    (unless (and dir (file-directory-p dir))
      (user-error "找不到可打开的目录：%s" dir))
    (call-process "open" nil 0 nil dir)
    (message "Finder: %s" dir)))

(provide 'init-tools)
;;; init-tools.el ends here