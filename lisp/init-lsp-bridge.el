;;; init-lsp-bridge.el --- 可选：用 lsp-bridge 替代 eglot -*- lexical-binding: t; -*-

;;; Commentary:
;; 默认配置用的是内置 eglot，本文件不加载。
;; 想切换成 lsp-bridge：
;;
;;   1) 克隆仓库（路径按需改）
;;        git clone https://github.com/manateelazycat/lsp-bridge.git \
;;          ~/config/lsp-bridge
;;   2) 首启动装依赖
;;        cd ~/config/lsp-bridge && python3 -m pip install -r requirements.txt
;;   3) 在 init.el 的模块列表里，把 init-lsp-bridge 放到 init-prog 之后：
;;        (dolist (module '(init-basic ... init-prog init-lsp-bridge ...))
;;
;; 注意：lsp-bridge 与 eglot 不要同时挂到同一个 major-mode，本文件会先摘掉 eglot-ensure。

;;; Code:

(defconst sorvin/lsp-bridge-dir
  (expand-file-name "~/config/lsp-bridge")
  "lsp-bridge 仓库位置。")

(if (not (file-exists-p (expand-file-name "lsp-bridge.el" sorvin/lsp-bridge-dir)))
    (warn "init-lsp-bridge: 没找到 %s，已跳过" sorvin/lsp-bridge-dir)

  (add-to-list 'load-path sorvin/lsp-bridge-dir)
  (add-to-list 'load-path (expand-file-name "acm" sorvin/lsp-bridge-dir))

  ;; 摘掉 init-prog.el 里挂的 eglot-ensure，避免两个 LSP 客户端抢同一个 buffer
  (dolist (hook '(python-mode-hook python-ts-mode-hook
                  js-ts-mode-hook tsx-ts-mode-hook typescript-ts-mode-hook
                  go-ts-mode-hook rust-ts-mode-hook
                  yaml-ts-mode-hook json-ts-mode-hook))
    (remove-hook hook #'eglot-ensure))

  (require 'lsp-bridge)

  (setq lsp-bridge-python-command (or (executable-find "python3") "python3")
        lsp-bridge-completion-popup-preview-mode-delay 0.25
        lsp-bridge-enable-org-babel t)

  (dolist (hook '(python-mode-hook python-ts-mode-hook
                  js-ts-mode-hook tsx-ts-mode-hook typescript-ts-mode-hook
                  go-ts-mode-hook rust-ts-mode-hook
                  yaml-ts-mode-hook json-ts-mode-hook))
    (add-hook hook #'lsp-bridge-mode)))

(provide 'init-lsp-bridge)
;;; init-lsp-bridge.el ends here