;;; init.el --- sorvin-emacs 入口 -*- lexical-binding: t; -*-

;;; Commentary:
;; 目录结构：
;;   early-init.el    启动前置优化（GC、界面框架、包源）
;;   init.el          入口，按顺序 require lisp/ 下的模块
;;   lisp/init-*.el   按功能拆分：基础 / 外观 / 补全 / 编程 / git / 终端 / org / 工具 / 键位 / 拼音输入
;;
;; 试运行（不影响其它配置）：
;;   ecfg run sorvin-emacs
;; 或直接指定目录：
;;   emacs --init-directory="$HOME/config/emacs-config/sorvin-emacs"
;;
;; 首次启动会自动安装缺少的包，需要联网。

;;; Code:

(when (version< emacs-version "30.1")
  (error "本配置需要 Emacs 30.1 及以上，当前版本为 %s" emacs-version))

(add-to-list 'load-path (expand-file-name "lisp" user-emacs-directory))

;;; 包系统（early-init 已关闭自动初始化）
(require 'package)
(package-initialize)

;;; use-package：Emacs 30 内置，统一默认延迟加载
(require 'use-package)
(require 'use-package-ensure nil t)

(setq use-package-always-ensure nil   ; 需要装的包在各自模块里显式写 :ensure t
      use-package-always-defer t
      use-package-expand-minimally t
      use-package-compute-statistics nil)

;;; Custom 变量单独存，避免 custom 写脏 init.el
(setq custom-file (expand-file-name "custom.el" user-emacs-directory))
(when (file-exists-p custom-file)
  (load custom-file :noerror))

;;; 按顺序加载模块，后面的可以覆盖前面的设置
(dolist (module '(init-basic
                  init-ui
                  init-edit
                  init-prog
                  init-git
                  init-terminal
                  init-org
                  init-window
                  init-tools
                  init-dashboard
                  init-holo
                  init-keys
                  init-evil
                  init-rime
                  init-text))   ; evil 之后：要往 leader 上挂编辑键
  (require module))

;;; 启动耗时
(add-hook 'emacs-startup-hook
          (lambda ()
            (message "sorvin-emacs 就绪 %.2fs（启动后 GC 阈值 %s）"
                     (float-time (time-subtract (current-time) before-init-time))
                     (file-size-human-readable gc-cons-threshold)))
          100)

(provide 'init)
;;; init.el ends here