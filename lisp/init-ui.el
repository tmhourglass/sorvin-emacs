;;; init-ui.el --- 字体、主题、模式行 -*- lexical-binding: t; -*-

;;; Commentary:
;; 不引入任何 UI 包：字体 + 内置 modus 主题 + 极简模式行。
;; 配色全部走 modus 的语义配色和 face 继承，明暗两套主题共用一套代码，
;; 不硬编码任何十六进制颜色。

;;; Code:

;;; 字体：挑一个本机真正存在的等宽字体
(defun sorvin/setup-font ()
  "按可用性设置默认字体与比例字体。"
  (let* ((candidates (if (eq system-type 'darwin)
                         '("JetBrainsMono Nerd Font" "JetBrains Mono" "SF Mono" "Menlo" "Monaco")
                       '("JetBrainsMono Nerd Font" "JetBrains Mono" "DejaVu Sans Mono")))
         (height (if (eq system-type 'darwin) 145 120))
         (family (seq-find (lambda (f) (find-font (font-spec :family f))) candidates)))
    (when family
      (set-face-attribute 'default nil :family family :height height)
      ;; 这两个 face 只换字体家族，绝对不要给 :height。
      ;; 给了绝对 height（比如 145）之后，凡是落到 fixed-pitch / variable-pitch 的文字
      ;; 就被钉死在那个像素高度，text-scale 放大缩小时完全不跟。
      (set-face-attribute 'fixed-pitch nil :family family)
      (set-face-attribute 'variable-pitch nil
                          :family (if (eq system-type 'darwin) "SF Pro Text" "Noto Sans")))))

(when (display-graphic-p)
  (sorvin/setup-font))

;;; ---------------- modus 主题的构造选项 ----------------
;; 这五个变量由 modus 在加载主题时才 defcustom 定义，先声明一下避免编译告警。
(defvar modus-themes-bold-constructs)
(defvar modus-themes-italic-constructs)
(defvar modus-themes-mixed-fonts)
(defvar modus-themes-prompts)
(defvar modus-themes-completions)

;; 必须在 load-theme 之前赋值：defcustom 不会覆盖已绑定的值，所以 setq 就能生效。
(setq modus-themes-bold-constructs t       ; 关键词、函数名用粗体
      modus-themes-italic-constructs t     ; 注释、文档串用斜体
      modus-themes-mixed-fonts t           ; 正文用比例字体，代码保持等宽
      modus-themes-prompts '(bold)         ; minibuffer 提示更清晰
      modus-themes-completions '((matches . (bold))
                                 (selection . (accented))))

;;; ---------------- 主题之外的细节微调 ----------------
(defun sorvin/tune-faces ()
  "在主题加载之后微调零散 face，全部用继承，明暗两套都协调。"
  ;; 行号：淡一档，当前行加粗不发亮，避免抢注意力
  (set-face-attribute 'line-number nil
                      :inherit 'shadow :background 'unspecified)
  (set-face-attribute 'line-number-current-line nil
                      :inherit '(bold default) :background 'unspecified)
  ;; 模式行去掉 3D 边框，和整体扁平风格一致
  (set-face-attribute 'mode-line nil :box nil)
  (set-face-attribute 'mode-line-inactive nil :box nil)
  ;; 选区延伸到行尾，复制多行时更好看
  (set-face-attribute 'region nil :extend t)
  ;; 分屏分隔线与竖边框压暗
  (set-face-attribute 'window-divider nil :inherit 'shadow)
  (set-face-attribute 'vertical-border nil :inherit 'shadow)
  ;; 补全里匹配到的部分加重，其余保持主题默认
  (set-face-attribute 'completions-common-part nil :inherit 'bold))

(defconst sorvin/heading-heights
  '((1 . 1.25) (2 . 1.15) (3 . 1.08) (4 . 1.0))
  "各级标题相对正文字号的比例。")

(defun sorvin/tune-headings ()
  "给各级标题设置字号层级，颜色仍由主题决定。
org / markdown 的标题面继承自 outline-N，两边一起设才能保证一致。"
  (require 'outline)
  (dolist (cell sorvin/heading-heights)
    (let ((level (car cell))
          (height (cdr cell)))
      (dolist (prefix '("outline-%d" "org-level-%d" "markdown-header-face-%d"))
        (let ((face (intern (format prefix level))))
          (when (facep face)
            (set-face-attribute face nil :height height)))))))

;;; 主题：跟随 macOS 明暗自动切换（Emacs 29+）
(defun sorvin/sync-theme (&rest _)
  "根据系统外观加载对应的 modus 主题，并重新应用 face 微调。"
  (let ((dark (and (boundp 'ns-system-appearance)
                   (eq ns-system-appearance 'dark))))
    (mapc #'disable-theme (copy-sequence custom-enabled-themes))
    (load-theme (if dark 'modus-vivendi 'modus-operandi) t)
    (sorvin/tune-faces)
    (sorvin/tune-headings)))

(sorvin/sync-theme)

;; org / markdown 晚于主题加载时，标题字号补设一次
(with-eval-after-load 'org (sorvin/tune-headings))
(with-eval-after-load 'markdown-mode (sorvin/tune-headings))

;; 系统外观变化时自动切换
(when (boundp 'ns-system-appearance-change-functions)
  (add-hook 'ns-system-appearance-change-functions #'sorvin/sync-theme))

;; 手动 M-x modus-themes-toggle 之后也要跟上
(when (boundp 'modus-themes-after-load-theme-hook)
  (add-hook 'modus-themes-after-load-theme-hook #'sorvin/tune-faces))

;;; 模式行：极简，但保留 flymake / eglot 的状态信息
(setq-default
 mode-line-format
 '("%e"
   mode-line-front-space
   " "
   (:eval (if (buffer-modified-p)
              (propertize "●" 'face 'warning)
            (propertize "○" 'face 'shadow)))
   " "
   mode-line-buffer-identification
   "   "
   mode-line-position
   (vc-mode ("  " vc-mode))
   mode-line-misc-info
   mode-line-end-spaces))

(setq mode-line-compact 'long
      mode-line-right-align-edge 'right-fringe)

;;; 分屏分隔线，视觉上更容易区分窗口
(setq window-divider-default-places 'right-only
      window-divider-default-bottom-width 1
      window-divider-default-right-width 8)
(window-divider-mode 1)

;;; 编程模式显示行号，文本/日志里不显示，减少噪音
(setq display-line-numbers-type 'relative)
(add-hook 'prog-mode-hook #'display-line-numbers-mode)
(add-hook 'conf-mode-hook #'display-line-numbers-mode)

;;; 启动时窗口最大化
;; 用 'maximized 而不是 'fullboth：铺满屏幕可用区域（留出菜单栏和 Dock），
;; 不进入 macOS 原生全屏，切换 Space 和 Cmd-Tab 都还是熟悉的节奏。
;; 挂在 window-setup-hook 且深度 -90，保证比欢迎界面的重新居中先跑，
;; 否则欢迎界面会按启动时的默认宽度（80 列）算居中，位置会偏。
(defun sorvin/frame-maximize ()
  "把首帧最大化到屏幕可用区域；非图形环境（终端里跑）跳过。"
  (when (display-graphic-p)
    (set-frame-parameter nil 'fullscreen 'maximized)))

(add-hook 'window-setup-hook #'sorvin/frame-maximize -90)

;;; 字号缩放
;; text-scale 只影响当前 buffer（每个 buffer 独立），这符合"临时放大看一段"的用法；
;; 想全局改动就改 init-ui.el 里的字体高度。
(defun sorvin/reset-text-scale ()
  "把当前 buffer 的字号恢复默认。"
  (interactive)
  (text-scale-set 0)
  (message "字号已复位"))

(defun sorvin/zero-key ()
  "0 键：缩放状态下复位字号，否则当 vim 的行首用。
0 在 vim 里是行首，直接抢掉会毁手感，所以做成按情况分流。"
  (interactive)
  (if (bound-and-true-p text-scale-mode)
      (sorvin/reset-text-scale)
    (if (fboundp 'evil-beginning-of-line)
        (evil-beginning-of-line)
      (back-to-indentation))))

(provide 'init-ui)
;;; init-ui.el ends here