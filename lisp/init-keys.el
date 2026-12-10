;;; init-keys.el --- 全局键位 -*- lexical-binding: t; -*-

;;; Commentary:
;; 只放全局、确认无冲突的绑定；包的专属键位留在各自模块的 :bind 里。
;; 完整键位表见 README.org。

;;; Code:

;;; 窗口与跳转
(global-set-key (kbd "M-o") #'other-window)
(global-set-key (kbd "C-x O") #'previous-multiframe-window)

;;; 帮助与信息
(global-set-key (kbd "C-h C-f") #'describe-function)
(global-set-key (kbd "C-h v") #'describe-variable)

;;; 快速重新加载本配置
(defun sorvin/reload-config ()
  "重新加载 init.el（改了配置不用重启）。"
  (interactive)
  (load-file (expand-file-name "init.el" user-emacs-directory))
  (message "配置已重载"))

(defun sorvin/open-init ()
  "打开本配置的 init.el。"
  (interactive)
  (find-file (expand-file-name "init.el" user-emacs-directory)))

(defun sorvin/open-early-init ()
  "打开本配置的 early-init.el。"
  (interactive)
  (find-file (expand-file-name "early-init.el" user-emacs-directory)))

(global-set-key (kbd "C-c R") #'sorvin/reload-config)

;;; macOS：Command+S 保存（其余 Command 组合仍交给系统）
(when (eq system-type 'darwin)
  (global-set-key (kbd "s-s") #'save-buffer))

(provide 'init-keys)
;;; init-keys.el ends here