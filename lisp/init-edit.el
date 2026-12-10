;;; init-edit.el --- 补全与搜索（vertico 家族） -*- lexical-binding: t; -*-

;;; Commentary:
;; 补全栈：vertico（垂直列表）+ orderless（乱序匹配）+ marginalia（注释）
;;         + consult（各类搜索命令）+ embark（结果上直接操作）
;;         + corfu/cape（buffer 内补全）+ jinx（拼写检查）
;; 这套全部是轻量前端，无 LSP 依赖，启动开销很小，因此用 :demand 常驻。

;;; Code:

;;; ---------------- 补全前端 ----------------
(use-package vertico
  :ensure t
  :demand t
  :init
  (setq vertico-count 12
        vertico-cycle t
        vertico-resize nil)
  :config
  (vertico-mode 1))

(use-package orderless
  :ensure t
  :demand t
  :init
  (setq completion-styles '(orderless basic)
        completion-category-defaults nil
        completion-category-overrides '((file (styles . (partial-completion)))))
  :config
  (orderless-define-completion-style orderless+initialism
    (orderless-matching-styles '(orderless-initialism orderless-literal orderless-regexp))))

(use-package marginalia
  :ensure t
  :demand t
  :config
  (marginalia-mode 1))

;;; ---------------- 搜索与跳转 ----------------
(use-package consult
  :ensure t
  :bind (("C-s"     . consult-line)
         ("C-x b"   . consult-buffer)
         ("C-c f"   . consult-ripgrep)
         ("C-c i"   . consult-imenu)
         ("C-c r"   . consult-recent-file)
         ("M-y"     . consult-yank-pop))
  :init
  (setq consult-narrow-key "<"
        consult-line-numbers-widen t
        consult-async-refresh-delay 0.15
        xref-show-xrefs-function #'consult-xref
        xref-show-definitions-function #'consult-xref)
  :config
  ;; 项目内搜索默认识别 git 根目录
  (setq consult-project-function
        (lambda (_)
          (locate-dominating-file default-directory ".git")))
  (consult-customize
   consult-theme :preview-key '(:debounce 0.2 any)
   consult-ripgrep consult-git-grep consult-grep
   consult-bookmark consult-recent-file consult-xref
   :preview-key '(:debounce 0.4 any)))

;;; ---------------- 结果上直接操作 ----------------
(use-package embark
  :ensure t
  :bind (("C-." . embark-act)
         ("M-." . embark-dwim)
         ("C-h B" . embark-bindings))
  :init
  (setq prefix-help-command #'embark-prefix-help-command))

(use-package embark-consult
  :ensure t
  :after (embark consult)
  :hook (embark-collect-mode . consult-preview-at-point-mode))

;;; ---------------- buffer 内补全 ----------------
(use-package corfu
  :ensure t
  :demand t
  :init
  (setq corfu-auto t
        corfu-auto-delay 0.15
        corfu-auto-prefix 2
        corfu-cycle t
        corfu-quit-at-boundary 'separator
        corfu-quit-no-match 'separator
        corfu-preview-current nil
        global-corfu-modes '((not eshell-mode
                                  shell-mode
                                  vterm-mode
                                  eat-mode
                                  treemacs-mode)))
  :config
  (global-corfu-mode 1)
  (corfu-popupinfo-mode 1)
  (setq corfu-popupinfo-delay '(0.4 . 0.2)))

(use-package cape
  :ensure t
  :demand t
  :init
  ;; 文件路径补全对所有 buffer 生效，够用且不打扰
  (add-hook 'completion-at-point-functions #'cape-file))

;;; ---------------- 拼写 ----------------
(use-package jinx
  :ensure t
  :hook ((text-mode . jinx-mode)
         (markdown-mode . jinx-mode))
  :init
  (setq jinx-languages "en_US"))

;;; ---------------- consult-line 里用 avy 挑行 ----------------
;; 用法：SPC s s 输入关键词 → 按 C-l → minibuffer 不关，
;; 原文窗口每个匹配点出现标号 → 按标号，直接落到那一行。
(defun sorvin/consult-line-avy ()
  "给 consult-line 当前的搜索词在原文窗口打 avy 标号。
minibuffer 全程不关：选完标号才用 exit-minibuffer 正常退出搜索。"
  (interactive)
  (require 'avy)                        ; avy-jump 在 avy.el 里，不 require 就没有
  (let* ((pattern (minibuffer-contents-no-properties))
         (win (minibuffer-selected-window))
         (mini (active-minibuffer-window)))
    (when (string-blank-p pattern)
      (user-error "先输入要搜的内容"))
    (unless (and (window-live-p win) (window-live-p mini))
      (user-error "找不到原来的窗口和 minibuffer"))
    (let ((avy-all-windows nil))        ; 只标原窗口，别串到别的窗口去
      ;; 兜底：万一 avy 在 minibuffer 里出状况，别把整个搜索炸掉
      (condition-case err
          (with-selected-window win
            (avy-jump
             (regexp-quote pattern)
             :action
             ;; 把命中的那一行填成唯一候选再正常退出，
             ;; 过滤和预览交给 consult 自己收拾，比手动挪 point 稳。
             (lambda (pos)
               (let ((line (save-excursion
                             (goto-char pos)
                             (buffer-substring-no-properties
                              (line-beginning-position) (line-end-position)))))
                 (with-selected-window mini
                   (delete-minibuffer-contents)
                   (insert line)
                   (exit-minibuffer))))))
        (error (message "avy 标号失败：%s" (error-message-string err)))))))

(defun sorvin/consult-line-avy-setup ()
  "只在 consult-line 的 minibuffer 里把 C-l 换成 avy 跳转。
用 copy-keymap 是为了不污染全局的 minibuffer 键位表。"
  (when (eq this-command 'consult-line)
    (let ((map (copy-keymap (or (current-local-map) (make-sparse-keymap)))))
      (define-key map (kbd "C-l") #'sorvin/consult-line-avy)
      (use-local-map map))))

(add-hook 'minibuffer-setup-hook #'sorvin/consult-line-avy-setup)

(provide 'init-edit)
;;; init-edit.el ends here