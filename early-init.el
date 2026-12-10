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
  "判断 macOS 当前是不是深色外观。
early-init 阶段 GUI 框架还没建，`ns-system-appearance' 不存在，只能问系统。"
  (or (and (boundp 'ns-system-appearance)
           (eq ns-system-appearance 'dark))
      (eq 0 (ignore-errors
              (call-process "defaults" nil nil nil "read" "-g" "AppleInterfaceStyle")))))

;; modus 的构造选项也必须在 load-theme 之前绑定：defcustom 不覆盖已绑定的值。
(setq modus-themes-bold-constructs t       ; 关键词、函数名用粗体
      modus-themes-italic-constructs t     ; 注释、文档串用斜体
      modus-themes-mixed-fonts t           ; 正文用比例字体，代码保持等宽
      modus-themes-prompts '(bold)         ; minibuffer 提示更清晰
      modus-themes-completions '((matches . (bold))
                                 (selection . (accented))))

;; early-init 阶段 macOS 的字体后端还没起来（find-font / font-family-list 全返回 nil），
;; 没法探测本机装了什么，所以只认上一次启动存下的结果；首次运行由 init-ui 探测后写入。
(when (eq initial-window-system 'ns)
  (when-let* ((family (sorvin/cached-font)))
    (sorvin/apply-font family))
  (load-theme (if (sorvin/system-dark-p) 'modus-vivendi 'modus-operandi) t))

;;; 7. macOS 键位约定：Command = super，Option = meta
(when (eq system-type 'darwin)
  (setq mac-command-modifier 'super
        mac-option-modifier 'meta
        mac-right-option-modifier 'none
        ns-use-native-fullscreen t
        ns-pop-up-frames nil))

(provide 'early-init)
;;; early-init.el ends here