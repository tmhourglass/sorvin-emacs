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
;; 候选标号（C-l）用的是 vertico 自带的 vertico-quick，见文件末尾，
;; 不用额外装包，也不占用 vertico-map 的键。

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
  :hook (embark-collect-mode . consult-preview-at-point-mode)
  :config
  ;; consult-line（SPC s s）默认导出成 occur buffer：只读，wgrep 也认不了。
  ;; 换成 grep 版导出，E 出来就是标准 grep buffer，C-c C-p 就能改。
  ;; 代价：跨文件的搜索才走这条路，非文件 buffer 的行会被丢掉。
  (setf (alist-get 'consult-location embark-exporters-alist)
        #'embark-consult-export-location-grep))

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
;; 中文笔记里 jinx 用的是 en_US 词典，每个汉字词都被当错字，满屏波浪线。
;; 加一条 predicate：词里带汉字就跳过，只留英文的拼写检查。
(defun sorvin/jinx-skip-cjk (start)
  "词里含中文字符时视为正确，不用检查。START 是词首，point 在词尾。"
  (and (string-match-p "\\cc" (buffer-substring-no-properties start (point)))
       t))

(use-package jinx
  :ensure t
  :hook ((text-mode . jinx-mode)
         (markdown-mode . jinx-mode))
  :init
  (setq jinx-languages "en_US")
  :config
  (add-hook 'jinx--predicates #'sorvin/jinx-skip-cjk))

;;; ---------------- consult-line 里按标号选行 ----------------
;; 用法：SPC s s 输入关键词 → 按 C-l → 每个候选前面出现标号（a s d f ...）
;; → 按标号，直接跳到那一行并结束搜索。标号在 minibuffer 里，不用 C-n / C-p。
;; 实现交给 vertico 自带的 vertico-quick，不再自己算 avy 标号。
(defun sorvin/consult-line-quick ()
  "在 consult-line 的 minibuffer 里按标号选候选。"
  (interactive)
  (require 'vertico-quick)
  ;; vertico-quick 自己会处理「没有候选」的情况，这里不用额外判断
  (vertico-quick-exit))

(defun sorvin/consult-line-quick-setup ()
  "只在 consult-line 的 minibuffer 里把 C-l 换成标号选择。
用 copy-keymap 是为了不污染全局的 minibuffer 键位表。"
  (when (eq this-command 'consult-line)
    (let ((map (copy-keymap (or (current-local-map) (make-sparse-keymap)))))
      (define-key map (kbd "C-l") #'sorvin/consult-line-quick)
      (use-local-map map))))

(add-hook 'minibuffer-setup-hook #'sorvin/consult-line-quick-setup)

(provide 'init-edit)
;;; init-edit.el ends here