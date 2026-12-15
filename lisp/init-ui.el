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

;;; ---------------- 主题之外的细节微调 ----------------
(defun sorvin/shift-color (color delta)
  "把 COLOR 的每个通道整体平移 DELTA（-255 到 255），做稳定可控的明暗微差。
不用 `color-lighten-name'：它按百分比插值，深色底上抬几档几乎没有变化。"
  (let ((rgb (ignore-errors (color-name-to-rgb color))))
    (when rgb
      (apply #'format "#%02x%02x%02x"
             (mapcar (lambda (c)
                       (round (* 255 (min 1.0 (max 0.0 (+ c (/ delta 255.0)))))))
                     rgb)))))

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
  ;; 有的主题（lazycat 就是）把模式行底色画成和正文一模一样、或者干脆用纯绿这种
  ;; 饱和色，配上 0.1 字高，整行就成了一条线，字全糊。底色跟正文几乎同色、
  ;; 或者饱和度太高时，改成比正文抬一档的灰阶；主题本来配色合适的就不动。
  (let* ((bg (ignore-errors (face-attribute 'default :background nil t)))
         (line-bg (ignore-errors (face-attribute 'mode-line :background nil t)))
         (rgb (and (stringp line-bg) (ignore-errors (color-name-to-rgb line-bg))))
         (sat (and rgb (- (apply #'max rgb) (apply #'min rgb)))))
    (when (and (stringp bg) rgb
               (or (ignore-errors (< (color-distance bg line-bg) 3000))
                   (> sat 0.7)))
      (let ((light-p (ignore-errors
                       (> (apply #'+ (color-name-to-rgb bg)) 1.5))))
        (set-face-attribute 'mode-line nil
                            :background (sorvin/shift-color bg (if light-p -14 14)))
        (set-face-attribute 'mode-line-inactive nil
                            :background (sorvin/shift-color bg (if light-p -7 7))))))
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

;;; ---------------- 主题：预设、切换 ----------------
;; 可选清单（sorvin/theme-presets）、上次的选择（var/theme-choice.eld）和首次
;; load-theme 都在 early-init —— 框架创建之前定主题才不花时间。
;; 这里只做三件事：切主题的命令、系统明暗变化时的对齐、以及切完之后的 face 微调。

(defun sorvin/remember (&rest plist)
  "把 PLIST 合并进 var/theme-choice.eld 再写回，不覆盖没提到的键。
预设和明暗偏好共用这个文件，所以不能直接重写整份。"
  (let ((saved (list :preset (sorvin/theme-choice)
                     :appearance (sorvin/appearance-choice))))
    (while plist
      (setq saved (plist-put saved (pop plist) (pop plist))))
    (make-directory (file-name-directory sorvin/theme-choice-file) t)
    (with-temp-file sorvin/theme-choice-file
      (prin1 saved (current-buffer)))))

(defun sorvin/set-appearance (mode)
  "指定用浅色还是深色，MODE 为 auto / light / dark；立即生效并记住。
auto 表示恢复跟随 macOS 系统外观。"
  (interactive
   ;; 候选是「light 浅色」这种带说明的串，只取前面那截做符号
   (list (intern (car (split-string
                       (completing-read "明暗："
                                        '("auto 跟随系统" "light 浅色" "dark 深色")
                                        nil t)
                       " ")))))
  (let ((mode (if (stringp mode) (intern (car (split-string mode))) mode)))
    (unless (memq mode '(auto light dark))
      (user-error "只认 auto / light / dark，收到 %S" mode))
    (sorvin/remember :appearance mode)
    (sorvin/sync-theme)
    (message "明暗：%s（当前主题 %s）"
             (pcase mode ('auto "跟随系统") ('light "浅色") ('dark "深色"))
             (car custom-enabled-themes))))

(defun sorvin/follow-system-appearance ()
  "恢复跟随 macOS 系统外观（明暗自动切换）。"
  (interactive)
  (sorvin/set-appearance 'auto))

(defun sorvin/toggle-appearance ()
  "在浅色和深色之间翻转，并固定下来，不再跟随系统。
想恢复跟随系统用 `sorvin/set-appearance' 传 auto。"
  (interactive)
  (sorvin/set-appearance (if (sorvin/system-dark-p) 'light 'dark)))

(defun sorvin/switch-theme (&optional preset)
  "切换主题预设（见 `sorvin/theme-presets'），并记住选择，下次启动直接生效。"
  (interactive)
  (let* ((alist (mapcar (lambda (cell)
                          (let ((id (car cell)))
                            (cons (format "%-16s %s" id (plist-get (cdr cell) :label)) id)))
                        sorvin/theme-presets))
         (current (or sorvin/theme-preset (sorvin/theme-choice)))
         (id (or preset
                 (cdr (assoc (completing-read "主题：" alist nil t nil nil
                                              (car (rassq current alist)))
                             alist)))))
    (when id
      (sorvin/apply-theme id)
      (sorvin/tune-faces)
      (sorvin/tune-headings)
      (sorvin/remember :preset id)
      (when (called-interactively-p 'interactive)
        (message "主题：%s（%s）" id
                 (plist-get (alist-get id sorvin/theme-presets) :label))))))

(defun sorvin/sync-theme (&rest _)
  "系统明暗变了就换成本预设的另一个变体，别的什么都不动。"
  (sorvin/apply-theme (or sorvin/theme-preset (sorvin/theme-choice)))
  (sorvin/tune-faces)
  (sorvin/tune-headings))

;; 启动时 early-init 已经载好主题，这里只补 face 微调与标题字号
(sorvin/sync-theme)

;; org / markdown 晚于主题加载时，标题字号补设一次
(with-eval-after-load 'org (sorvin/tune-headings))
(with-eval-after-load 'markdown-mode (sorvin/tune-headings))

;; 系统外观变化时自动切换明暗变体
(when (boundp 'ns-system-appearance-change-functions)
  (add-hook 'ns-system-appearance-change-functions #'sorvin/sync-theme))

;; 手动 M-x modus-themes-toggle 之后也要跟上
(when (boundp 'modus-themes-after-load-theme-hook)
  (add-hook 'modus-themes-after-load-theme-hook #'sorvin/tune-faces))

;;; ---------------- 非当前窗口压暗（dimmer） ----------------
;; 只在选中的 window 里保持原色，其余窗口的缓冲区压暗一档，眼睛好跟。
;; 不在启动路径上加载：启动完成、空闲 0.8s 后才 require + 开启。
(defun sorvin/dimmer-autostart ()
  "空闲后自动开启 dimmer。"
  (when (require 'dimmer nil t)
    (dimmer-mode 1)))

(defun sorvin/dimmer-toggle ()
  "手动开关 dimmer。"
  (interactive)
  (if (require 'dimmer nil t)
      (dimmer-mode 'toggle)
    (user-error "dimmer 没装")))

;; 主题包本身不需要在启动时加载，装上即可让 load-theme 找到
(use-package color-theme-sanityinc-tomorrow
  :ensure t
  :defer t)

(use-package color-theme-sanityinc-solarized
  :ensure t
  :defer t)

;; lazycat 不在 MELPA，走 package-vc 从 GitHub 装
(use-package lazycat-theme
  :vc (:url "https://github.com/manateelazycat/lazycat-theme")
  :defer t)

(use-package dimmer
  :ensure t
  :defer t
  :init
  ;; 0.28 足够区分主次，又不会把非当前窗口压到看不清
  (setq dimmer-fraction 0.28
        dimmer-adjustment-mode :foreground)
  (run-with-idle-timer 0.8 nil #'sorvin/dimmer-autostart))

(defun sorvin/window-badge ()
  "多窗口时在模式行前面显示当前窗口的编号，和 SPC 数字对应。
只有一个窗口时不显示，省地方。"
  (when (and (> (length (window-list nil 'nomini)) 1)
             (fboundp 'sorvin/window-number))
    (propertize (format "%d" (sorvin/window-number)) 'face 'bold)))

;;; 模式行：极简，但 buffer 名和主模式必须一眼看得见
(defun sorvin/modeline-buffer-name ()
  "模式行上的 buffer 名：文件名加粗，前面挂一截灰色目录方便区分同名文件。
太长截断到 40 列，完整路径放 tooltip。"
  (let* ((file (buffer-file-name))
         (name (if file (file-name-nondirectory file) (buffer-name)))
         (dir (when file
                (let* ((proj (ignore-errors (project-current nil)))
                       (root (and proj (project-root proj))))
                  (if root
                      (file-relative-name (file-name-directory file) root)
                    (abbreviate-file-name (file-name-directory file))))))
         (short (if (> (string-width name) 40)
                    (truncate-string-to-width name 39 nil nil "…")
                  name)))
    (concat
     (when (and dir (not (string= dir "./")) (not (string-empty-p dir)))
       (propertize dir 'face 'shadow 'mouse-face 'mode-line-highlight))
     (propertize short
                 'face 'mode-line-buffer-id
                 'help-echo (or file (buffer-name))
                 'mouse-face 'mode-line-highlight))))

(defun sorvin/modeline-mode-name ()
  "当前主模式的名字，用主题的强调色，tooltip 里给完整的模式符号。"
  (let ((name (format-mode-line mode-name)))
    (if (or (null name) (string-empty-p name))
        ""
      (propertize name
                  'face 'mode-line-emphasis
                  'help-echo (format "%s" major-mode)
                  'mouse-face 'mode-line-highlight))))

(setq-default
 mode-line-format
 '("%e"
   mode-line-front-space
   (:eval (sorvin/window-badge))
   " "
   (:eval (if (buffer-modified-p)
              (propertize "●" 'face 'warning)
            (propertize "○" 'face 'shadow)))
   " "
   (:eval (sorvin/modeline-buffer-name))
   "   "
   (:eval (sorvin/modeline-mode-name))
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