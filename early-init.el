;;; early-init.el --- 启动前置优化（Emacs 30+） -*- lexical-binding: t; -*-

;;; Commentary:
;; 这个文件在 GUI 与包系统初始化之前执行，只放"越早越省"的东西：
;; GC 阈值、文件名处理句柄、界面框架、包源、原生编译。

;;; Code:

;;; 1. 垃圾回收：启动期几乎不回收，启动后恢复常值
(defconst sorvin/gc-cons-threshold (* 32 1024 1024)
  "启动完成后恢复使用的 gc-cons-threshold。")

(setq gc-cons-threshold most-positive-fixnum
      gc-cons-percentage 0.6)

(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold sorvin/gc-cons-threshold
                  gc-cons-percentage 0.1))
          100)

;;; 2. 启动期清空 file-name-handler-alist（require/load 每次都要查它）
(defconst sorvin/file-name-handler-alist file-name-handler-alist)
(setq file-name-handler-alist nil)

(add-hook 'emacs-startup-hook
          (lambda ()
            (setq file-name-handler-alist sorvin/file-name-handler-alist))
          100)

;;; 3. 包管理：这里只声明源，初始化交给 init.el 显式执行
(setq package-archives
      '(("gnu"    . "https://elpa.gnu.org/packages/")
        ("nongnu" . "https://elpa.nongnu.org/nongnu/")
        ("melpa"  . "https://melpa.org/packages/"))
      package-archive-priorities
      '(("gnu" . 3) ("nongnu" . 2) ("melpa" . 1))
      ;; 关闭自动初始化，由 init.el 显式调用 package-initialize
      package-enable-at-startup nil
      ;; quickstart（把 34 个 *-autoloads.el 合并成一个）实测省不出时间：
      ;; 合并文件本身 248K，加载成本和逐个走 autoloads 打平，还多一步要手动 refresh。
      package-quickstart nil)

;;; 4. 原生编译
(when (and (fboundp 'native-comp-available-p) (native-comp-available-p))
  (setq native-comp-async-report-warnings-errors 'silent
        native-comp-jit-compilation t))

;;; 5. 界面框架：先关掉，减少首帧闪烁
(setq inhibit-default-init t
      inhibit-startup-screen t
      inhibit-startup-echo-area-message user-login-name
      initial-scratch-message nil
      frame-inhibit-implied-resize t
      inhibit-compacting-font-caches t
      use-dialog-box nil
      use-file-dialog nil
      load-prefer-newer t)

(push '(menu-bar-lines . 0) default-frame-alist)
(push '(tool-bar-lines . 0) default-frame-alist)
(push '(vertical-scroll-bars) default-frame-alist)
(push '(horizontal-scroll-bars) default-frame-alist)

(when (fboundp 'menu-bar-mode) (menu-bar-mode -1))
(when (fboundp 'tool-bar-mode) (tool-bar-mode -1))
(when (fboundp 'scroll-bar-mode) (scroll-bar-mode -1))

;;; 6. 外观：字体和主题必须赶在 GUI 框架创建之前定下来
;; 原因：框架一旦建出来，再改 default face 的字号或者 load-theme，Emacs 要把整帧的
;; face 重新算一遍。实测这两步在 macOS 上各占 0.6–0.7s；放在框架创建之前几乎免费。
(defconst sorvin/font-candidates
  (if (eq system-type 'darwin)
      '("JetBrains Mono" "JetBrainsMono Nerd Font" "SF Mono" "Menlo" "Monaco")
    '("JetBrains Mono" "JetBrainsMono Nerd Font" "DejaVu Sans Mono"))
  "按优先级排列的等宽字体候选。")

(defconst sorvin/font-cache-file
  (expand-file-name "var/font-choice.eld" user-emacs-directory)
  "上一次探测到的可用字体，early-init 阶段靠它免探测地设字体。")

(defun sorvin/apply-font (family)
  "把 FAMILY 设成默认等宽字体，比例字体保持系统无衬线。
只换字体家族，绝不给 fixed-pitch / variable-pitch 设 :height——
设了绝对高度之后，落在这些 face 上的文字（org 表格、markdown 正文）
就不跟 text-scale 缩放走了。"
  (set-face-attribute 'default nil :family family
                      :height (if (eq system-type 'darwin) 145 120))
  (set-face-attribute 'fixed-pitch nil :family family)
  (set-face-attribute 'variable-pitch nil
                      :family (if (eq system-type 'darwin) "SF Pro Text" "Noto Sans")))

(defun sorvin/cached-font ()
  "读上一次启动探测到的字体家族；没有或读不出来则返回 nil。"
  (when (file-readable-p sorvin/font-cache-file)
    (ignore-errors
      (with-temp-buffer
        (insert-file-contents sorvin/font-cache-file)
        (plist-get (read (current-buffer)) :family)))))

(defun sorvin/system-dark-p ()
  "当前该用深色还是浅色。
手工指定过（`sorvin/appearance-choice' 是 light / dark）就听手工的，否则问 macOS。
early-init 阶段 GUI 框架还没建，`ns-system-appearance' 不存在，只能问系统。"
  (pcase (sorvin/appearance-choice)
    ('dark t)
    ('light nil)
    (_ (or (and (boundp 'ns-system-appearance)
                (eq ns-system-appearance 'dark))
           (eq 0 (ignore-errors
                   (call-process "defaults" nil nil nil "read" "-g" "AppleInterfaceStyle")))))))

;;; ---------- 可选主题清单 ----------
;; 每项 :light / :dark 两个变体，跟随 macOS 明暗自动取一个。
;; 除了 modus，其余都是第三方包：tomorrow 来自 purcell（MELPA），lazycat 来自
;; manateelazycat（GitHub，package-vc 安装）。它们只在被选中时才 load-theme。
(defconst sorvin/theme-presets
  '((modus             :label "modus（默认）"       :light modus-operandi        :dark modus-vivendi)
    (tomorrow          :label "tomorrow"          :light sanityinc-tomorrow-day :dark sanityinc-tomorrow-night)
    (tomorrow-blue     :label "tomorrow blue（固定深色）"     :fixed sanityinc-tomorrow-blue)
    (tomorrow-eighties :label "tomorrow eighties（固定深色）" :fixed sanityinc-tomorrow-eighties)
    (solarized         :label "solarized"         :light sanityinc-solarized-light :dark sanityinc-solarized-dark)
    (lazycat           :label "lazycat"           :light lazycat-light          :dark lazycat-dark))
  "可选主题预设：id → (:label 名字 :light 浅色变体 :dark 深色变体)。
带 :fixed 的是单主题，不跟随系统明暗（tomorrow 的 blue / eighties 只有深色版）。")

(defconst sorvin/theme-choice-file
  (expand-file-name "var/theme-choice.eld" user-emacs-directory)
  "上次选的主题预设，启动时靠它直接加载，不必进 init-ui。")

(defun sorvin/choice (key &optional default)
  "读 var/theme-choice.eld 里 KEY 的值；没写过就用 DEFAULT。"
  (or (and (file-readable-p sorvin/theme-choice-file)
           (ignore-errors
             (with-temp-buffer
               (insert-file-contents sorvin/theme-choice-file)
               (plist-get (read (current-buffer)) key))))
      default))

(defun sorvin/theme-choice ()
  "上次选中的主题预设 id；没有则用 modus。"
  (sorvin/choice :preset 'modus))

(defun sorvin/appearance-choice ()
  "明暗偏好：auto 跟随 macOS，light / dark 是手工指定。
手工指定的值优先于系统，`sorvin/system-dark-p' 先看它。"
  (sorvin/choice :appearance 'auto))

(defun sorvin/theme-for (preset dark)
  "PRESET 在 DARK 外观下该用哪个主题符号；:fixed 的单主题不看明暗。"
  (let ((spec (alist-get preset sorvin/theme-presets)))
    (or (plist-get spec :fixed)
        (plist-get spec (if dark :dark :light)))))

(defun sorvin/contrast-color (bg)
  "给背景色 BG 挑一个读得清的前景色（黑或白）。
early-init 阶段颜色后端还没起来，`color-name-to-rgb' 会报 numberp nil，
所以 #RRGGBB 直接按十六进制自己算，其它写法再退回去问 Emacs。"
  (let* ((hex (and (stringp bg)
                   (string-prefix-p "#" bg)
                   (= 7 (length bg))))
         (rgb (if hex
                  (list (/ (string-to-number (substring bg 1 3) 16) 255.0)
                        (/ (string-to-number (substring bg 3 5) 16) 255.0)
                        (/ (string-to-number (substring bg 5 7) 16) 255.0))
                (and (stringp bg) (ignore-errors (color-name-to-rgb bg))))))
    (if (and rgb (> (+ (* 0.299 (nth 0 rgb)) (* 0.587 (nth 1 rgb)) (* 0.114 (nth 2 rgb)))
                     0.55))
        "#000000"
      "#ffffff")))

(defun sorvin/sanitize-mode-line-specs (theme)
  "就地修掉 THEME 里模式行的 0.1 字高和前景等于背景的写法。
必须在 GUI 框架创建之前做：lazycat 这类主题默认让位给 awesome-tray，
把 mode-line 的前景色设成与背景同色、字高 0.1；等框架建好再改 face，
Emacs 要重算整帧，实测多花 0.5s。直接改主题记录的 spec 就没这一步。"
  (dolist (entry (get theme 'theme-settings))
    (when (and (eq (car entry) 'theme-face)
               (memq (cadr entry) '(mode-line mode-line-inactive mode-line-emphasis
                                    mode-line-buffer-id mode-line-highlight)))
      (dolist (spec (nth 3 entry))
        ;; spec 是 (DISPLAY PLIST) 或 (DISPLAY . PLIST)，两种都认。
        (let* ((tail (cdr spec))
               (inner (and (consp tail) (null (cdr tail))
                           (consp (car tail)) (keywordp (car (car tail)))
                           (car tail)))
               (plist (or inner tail)))
          ;; 手工重建 plist 去掉 :height（cl-remf 在 early-init 里会炸）
          (let (out)
            (while plist
              (let ((k (pop plist))
                    (v (pop plist)))
                (unless (eq k :height)
                  (push k out)
                  (push v out))))
            (setq plist (nreverse out)))
          (let ((bg (plist-get plist :background))
                (fg (plist-get plist :foreground)))
            (when (and (stringp bg) (stringp fg) (string= fg bg))
              ;; early-init 阶段还没有 default frame，`face-attribute` 会报
              ;; Invalid face，这里只按背景亮度选黑白。
              (setcar (cdr (plist-member plist :foreground))
                      (sorvin/contrast-color bg))))
          (if inner (setcar tail plist) (setcdr spec plist)))))))

(defun sorvin/fix-modeline-visibility ()
  "把被主题藏起来的模式行救回来。
有的主题（lazycat 就是）默认把模式行让位给 awesome-tray：前景背景同色、字高 0.1
缩到看不见。统一恢复成正常字号；前景和背景撞色时再补一个可读的前景，
背景仍用主题的强调色。"
  ;; early-init 阶段没有 default frame，face-attribute 会报 Invalid face，
  ;; 那种情况下交给 `sorvin/sanitize-mode-line-specs' 事先改好 spec 就够了。
  (ignore-errors
    (dolist (face '(mode-line mode-line-inactive mode-line-emphasis
                    mode-line-buffer-id mode-line-highlight))
      (when (facep face)
        ;; 字高必须是 unspecified：0.1 那种会把模式行压没，还得多算一次字体
        (set-face-attribute face nil :height 'unspecified)
        (let ((fg (face-attribute face :foreground nil 'default))
              (bg (face-attribute face :background nil 'default)))
          (when (and (stringp fg) (stringp bg) (string= fg bg))
            (set-face-attribute face nil
                                :foreground (or (and (eq face 'mode-line-inactive)
                                                     (ignore-errors
                                                       (face-attribute 'shadow :foreground nil 'default)))
                                                (sorvin/contrast-color bg)))))))))

(defvar sorvin/theme-preset nil
  "当前生效的主题预设 id。")

(defun sorvin/apply-theme (preset)
  "按系统明暗启用 PRESET 的主题，并把它记成当前预设。
已经启用同一个主题时不重复 disable/load，切主题不会闪。"
  (let ((theme (sorvin/theme-for preset (sorvin/system-dark-p))))
    (when (and theme (not (memq theme custom-enabled-themes)))
      (mapc #'disable-theme (copy-sequence custom-enabled-themes))
      (condition-case err
          (progn
            ;; 先只把主题读进来（不启用），改完模式行的 spec 再启用，
            ;; 这样框架创建时拿到的就是可读的模式行。
            (load-theme theme t t)
            (sorvin/sanitize-mode-line-specs theme)
            (enable-theme theme))
        (error (message "加载主题 %s 失败：%s" theme (error-message-string err)))))
    (sorvin/fix-modeline-visibility)
    (setq sorvin/theme-preset preset)))

;; modus 的构造选项也必须在 load-theme 之前绑定：defcustom 不覆盖已绑定的值。
(setq modus-themes-bold-constructs t       ; 关键词、函数名用粗体
      modus-themes-italic-constructs t     ; 注释、文档串用斜体
      modus-themes-mixed-fonts t           ; 正文用比例字体，代码保持等宽
      modus-themes-prompts '(bold)         ; minibuffer 提示更清晰
      modus-themes-completions '((matches . (bold))
                                 (selection . (accented))))

;; early-init 阶段 macOS 的字体后端还没起来（find-font / font-family-list 全返回 nil），
;; 没法探测本机装了什么，所以只认上一次启动存下的结果；首次运行由 init-ui 探测后写入。
;; 主题同理：这里只有 package-user-dir 下的目录名，还没有 package-initialize，
;; 所以要自己把 elpa/ 的每个包目录挂到 load-path（lazycat 的主题文件要 require
;; lazycat-theme）和 custom-theme-load-path（load-theme 靠它找文件）。
(dolist (dir (ignore-errors (directory-files package-user-dir t "\\`[^.]")))
  (when (file-directory-p dir)
    (add-to-list 'load-path dir)
    (add-to-list 'custom-theme-load-path dir)))

(when (eq initial-window-system 'ns)
  (when-let* ((family (sorvin/cached-font)))
    (sorvin/apply-font family))
  (sorvin/apply-theme (sorvin/theme-choice)))

;;; 7. macOS 键位约定：Command = super，Option = meta
(when (eq system-type 'darwin)
  (setq mac-command-modifier 'super
        mac-option-modifier 'meta
        mac-right-option-modifier 'none
        ns-use-native-fullscreen t
        ns-pop-up-frames nil))

(provide 'early-init)
;;; early-init.el ends here