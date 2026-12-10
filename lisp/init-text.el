;;; init-text.el --- 编辑增强：文本对象、跳转、批量替换、结构化编辑 -*- lexical-binding: t; -*-

;;; Commentary:
;; 四块内容，全部纯 Elisp，不需要外部命令：
;;   1. evil 生态三个高频件：surround（加/换/删括号引号）、commentary（gcc 注释）、
;;      matchit（让 % 在 python/shell/yaml 的 if/end、<% %> 之间跳）
;;   2. 跳转：avy。看到哪就跳到哪，不用数行数
;;   3. 选中与批量替换：expand-region（逐步扩选）、iedit（同名符号一起改）、
;;      wgrep（在 grep 结果里直接改，改完 C-c C-c 落盘）
;;   4. 结构化编辑：复制行、大小写、按分隔符对齐、排序、去重、按正则删/留行
;;      这几条是数据开发最常用的：SQL 列对齐、导出去重、日志筛行
;;
;; 本模块必须在 init-evil 之后加载（要往 SPC leader 上挂键）。

;;; Code:

;;; ---------------- evil 生态 ----------------
;; ys/cs/ds 三件套：ysiw" 给当前词加引号、cs"' 换引号、ds( 删括号
;; 注意 :demand t 不能省：本配置全局 use-package-always-defer 为 t，
;; 只写 :after evil 的话 use-package 只会"等 evil 加载完再等它自己加载"，
;; 结果永远不加载，模式也就永远不开。
(use-package evil-surround
  :ensure t
  :after evil
  :demand t
  :config
  (global-evil-surround-mode 1))

;; gcc 注释当前行、gc 注释选区（跟着 vim 的肌肉记忆走）
(use-package evil-commentary
  :ensure t
  :after evil
  :demand t
  :config
  (evil-commentary-mode 1))

;; evil-matchit（让 % 在 if/endif 之间跳）暂时没装：
;; nongnu 上的 tarball 已 404，MELPA 侧取不到，装它会直接报错。
;; 想要的话两边任一可行：
;;   1. 等上游修复后在这里加 (use-package evil-matchit :ensure t :demand t
;;                                        :config (global-evil-matchit-mode 1))
;;   2. git clone https://github.com/redguardtoo/evil-matchit 放进 site-lisp
;; 括号和 HTML 标签的 % 跳转 evil 本身已经支持，缺的只是 if/end 这类块跳转。

;;; ---------------- 跳转 ----------------
(use-package avy
  :ensure t
  :init
  (setq avy-timeout-seconds 0.25
        avy-all-windows t
        avy-background nil))

;;; ---------------- 选中与批量替换 ----------------
(use-package expand-region
  :ensure t
  :bind ("C-=" . sorvin/expand-region))

;; normal 状态下先进入 visual，再逐步扩大；visual 里可继续 C-= 扩大、C-- 缩小
(defun sorvin/expand-region ()
  "逐步扩大选区；evil normal/motion 状态下先切到 visual。"
  (interactive)
  (when (bound-and-true-p evil-mode)
    (unless (eq evil-state 'visual)
      (evil-visual-char)))
  (call-interactively #'er/expand-region))

(use-package iedit
  :ensure t
  :bind ("C-;" . iedit-mode))

;; 在 grep/occur 结果里直接编辑，C-c C-c 写回原文件
(use-package wgrep
  :ensure t
  ;; 必须早点加载：wgrep 是在自己被 load 时才把自己挂到 grep-setup-hook 上的。
  ;; 之前用 :commands 延迟加载，结果是 grep buffer 里 C-c C-p 根本没定义。
  :demand t
  :init
  (setq wgrep-auto-save-buffer t))

;;; ---------------- 结构化编辑 ----------------

(defun sorvin/align-by (char)
  "按 CHAR 对齐选中区域，列之间留一个空格。
SQL 的 SELECT 列表、YAML 的 key、CSV 都适用，比 align-regexp 少一步输入。"
  (interactive "c对齐字符: ")
  (unless (use-region-p)
    (user-error "先选中要对齐的区域"))
  (align-regexp (region-beginning) (region-end)
                (concat "\\(\\s-*\\)" (regexp-quote (char-to-string char)))
                1 1 t))

;;; ---------------- 挂到 SPC leader ----------------
(with-eval-after-load 'general
  (general-define-key
   :states '(normal visual motion)
   :prefix "SPC"
   ;; 跳转
   "j"  '(:ignore t :which-key "跳转")
   "jj" #'avy-goto-char-timer
   "jc" #'avy-goto-char
   "jl" #'avy-goto-line
   "jw" #'avy-goto-word-1
   ;; 编辑
   "e"  '(:ignore t :which-key "编辑")
   "ed" #'duplicate-dwim
   "eu" #'upcase-dwim
   "el" #'downcase-dwim
   "ec" #'capitalize-dwim
   "ea" #'sorvin/align-by
   "eA" #'align-regexp
   "es" #'sort-lines
   "eS" #'delete-duplicate-lines
   "ef" #'flush-lines
   "ek" #'keep-lines
   "ei" #'iedit-mode
   "ev" #'sorvin/expand-region))

;; visual 状态里可以直接 C-= 扩大、C-- 缩小
(with-eval-after-load 'evil
  (evil-define-key 'visual global
    (kbd "C-=") #'er/expand-region
    (kbd "C--") #'er/contract-region))

(provide 'init-text)
;;; init-text.el ends here