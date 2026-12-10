;;; init-ui.el --- 字体、主题、模式行 -*- lexical-binding: t; -*-

;;; Commentary:
;; 不引入任何 UI 包：字体 + 内置 modus 主题 + 极简模式行。
;; 配色全部走 modus 的语义配色和 face 继承，明暗两套主题共用一套代码，
;; 不硬编码任何十六进制颜色。

;;; Code:

;;; 字体：真正的设置放在 early-init（框架创建前那份才免费）
;; 框架建好之后再改字号，Emacs 要重算整帧 face，macOS 上要 0.6s 以上。
;; 但 early-init 阶段字体后端还没起来，探测不了本机装了什么，只能吃上次的缓存；
;; 这里负责探测一次、写缓存，顺便纠正字体被卸载之类的情况。
(defun sorvin/sync-font (&optional quiet)
  "确认默认字体真的存在；不存在就换成候选里第一个装了的，并把结果写进缓存。
QUIET 非 nil 时不打印消息。"
  (when (display-graphic-p)
    (let* ((current (face-attribute 'default :family))
           (family (seq-find (lambda (f) (find-font (font-spec :family f)))
                             sorvin/font-candidates)))
      (when (and family (not (equal family current)))
        (sorvin/apply-font family)
        (unless quiet (message "字体换成 %s" family)))
      (when (and family (not (equal family (sorvin/cached-font))))
        (make-directory (file-name-directory sorvin/font-cache-file) t)
        (with-temp-file sorvin/font-cache-file
          (prin1 (list :family family) (current-buffer))))
      family)))

(sorvin/sync-font)

;;; ---------------- 主题：选项与首次加载在 early-init ----------------
;; modus-themes-* 必须在 load-theme 之前 setq，所以那几行连同首次 load-theme
;; 一起放在 early-init.el；这里只负责"系统明暗变了就换主题"和 face 微调。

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
  "根据系统外观对齐主题，并重新应用 face 微调。
启动时 early-init 已经按系统外观载入过主题，这里只在明暗真的变了时才切换。"
  (let* ((dark (and (boundp 'ns-system-appearance)
                    (eq ns-system-appearance 'dark)))
         (theme (if dark 'modus-vivendi 'modus-operandi)))
    (unless (memq theme custom-enabled-themes)
      (mapc #'disable-theme (copy-sequence custom-enabled-themes))
      (load-theme theme t))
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