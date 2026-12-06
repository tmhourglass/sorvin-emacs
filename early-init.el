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
      ;; quickstart 与 --init-directory 混用容易踩坑，先关掉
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

;;; 6. macOS 键位约定：Command = super，Option = meta
(when (eq system-type 'darwin)
  (setq mac-command-modifier 'super
        mac-option-modifier 'meta
        mac-right-option-modifier 'none
        ns-use-native-fullscreen t
        ns-pop-up-frames nil))

(provide 'early-init)
;;; early-init.el ends here