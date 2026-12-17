;;; init-terminal.el --- 终端与 pi Agent 启动器 -*- lexical-binding: t; -*-

;;; Commentary:
;; vterm：C 绑定 libvterm，跑 pi / zellij / htop 这类全屏 TUI 最稳，首选。
;; eat  ：纯 Elisp，不需要编译，作为 vterm 装不上时的备选。
;; 注意：eshell / ansi-term 跑不了 pi 这类 curses 程序，这里不装按键。
;;
;; vterm 依赖：brew install cmake libvterm

;;; Code:

;;; ---------------- vterm ----------------
(use-package vterm
  :ensure t
  :commands (vterm vterm-other-window)
  :init
  (setq vterm-max-scrollback 10000
        vterm-kill-buffer-on-exit nil
        vterm-buffer-name-string "vterm: %s")
  :config
  (setq vterm-shell (or (executable-find "zsh") shell-file-name))
  ;; 终端里不玩模态：ESC 要原样送给 pi / vim / htop。
  ;; 留在 evil 的 normal/insert 里，ESC 会被 evil 吃掉（退出插入模式），
  ;; 程序那边永远收不到，pi 的补全菜单就退不出去。
  (with-eval-after-load 'evil
    (evil-set-initial-state 'vterm-mode 'emacs))
  ;; C-c 被 Emacs 当前缀（exceptions 里有），发真 C-c 用 vterm 自带的 C-c C-c；
  ;; ESC 默认没键，这里补一个 C-c C-e
  (define-key vterm-mode-map (kbd "C-c C-e") #'vterm-send-escape)
  ;; 兜底：按 C-c C-k 之后的那个键原样发给终端，不经过 Emacs 任何 keymap
  (define-key vterm-mode-map (kbd "C-c C-k") #'vterm-send-next-key))

;;; ---------------- eat（备选） ----------------
(use-package eat
  :ensure t
  :commands (eat eat-other-window))

;;; ---------------- 项目根目录与 pi 启动 ----------------
(defun sorvin/project-root ()
  "返回当前 buffer 所在 git 仓库根目录；找不到就返回 `default-directory'。"
  (file-name-as-directory
   (expand-file-name
    (or (locate-dominating-file default-directory ".git")
        default-directory))))

(defun sorvin/vterm-here ()
  "在项目根目录开一个 vterm。"
  (interactive)
  (let ((default-directory (sorvin/project-root)))
    (vterm (generate-new-buffer-name
            (format "vterm: %s" (file-name-nondirectory
                                 (directory-file-name default-directory)))))))

(defun sorvin/run-pi ()
  "在项目根目录开 vterm 并启动 pi。
PATH 里没 homebrew 时也能找到（从 Dock 启动的 GUI Emacs 常见），
所以把 pi 所在目录显式拼进 shell 的 PATH 再启动。"
  (interactive)
  (let* ((pi (or (executable-find "pi") "/opt/homebrew/bin/pi"))
         (bin-dir (file-name-directory pi))
         (default-directory (sorvin/project-root)))
    (unless (file-executable-p pi)
      (user-error "没找到 pi，先按 README 的「pi Agent」一节装好"))
    (vterm (generate-new-buffer-name "pi"))
    (let ((buf (current-buffer)))
      ;; 等 shell 起好再发命令，避免字符丢失
      (run-at-time 0.5 nil
                   (lambda ()
                     (when (buffer-live-p buf)
                       (with-current-buffer buf
                         (vterm-send-string
                          (format "PATH=%s:$PATH %s" bin-dir pi))
                         (vterm-send-return))))))))

(defvar sorvin/terminal-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "v") #'sorvin/vterm-here)
    (define-key map (kbd "p") #'sorvin/run-pi)
    (define-key map (kbd "e") #'eat)
    (define-key map (kbd "s") #'shell)
    map)
  "C-c t 前缀：终端与 Agent 相关命令。")

(global-set-key (kbd "C-c t") sorvin/terminal-map)

(provide 'init-terminal)
;;; init-terminal.el ends here