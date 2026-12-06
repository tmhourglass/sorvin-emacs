;;; init-prog.el --- 编程：LSP、格式化、语言模式 -*- lexical-binding: t; -*-

;;; Commentary:
;; 默认用内置 eglot（零额外依赖、稳定）。
;; 想换 lsp-bridge，见 lisp/init-lsp-bridge.el 顶部说明。
;;
;; 对外部命令有依赖的格式化器：ruff（Python）、sqlfluff（SQL）、prettier（md/json）。
;; 没装的话 apheleia 会静默跳过，不影响编辑。

;;; Code:

;;; ---------------- 通用编程体验 ----------------
(add-hook 'prog-mode-hook #'subword-mode)
(add-hook 'prog-mode-hook #'eldoc-mode)

(setq compilation-ask-about-save nil)

;;; ---------------- treesit（Emacs 29+ 内置） ----------------
(use-package treesit-auto
  :ensure t
  :init
  (setq treesit-auto-install 'prompt)  ; 缺语法时提示，不偷偷下载
  :config
  (global-treesit-auto-mode 1)
  (treesit-auto-add-to-auto-mode-alist 'all))

;;; ---------------- Eglot ----------------
(use-package eglot
  :ensure nil
  :init
  (setq eglot-sync-connect nil
        eglot-connect-timeout 30
        eglot-autoshutdown t
        ;; Emacs 30 里由 eglot-events-buffer-size 更名而来
        eglot-events-buffer-config '(:size 0 :format short)
        eldoc-echo-area-use-multiline-p nil)
  :bind (("C-c l r" . eglot-reconnect)
         ("C-c l a" . eglot-code-actions)
         ("C-c l f" . eglot-format)
         ("C-c l s" . eglot-shutdown))
  :hook ((python-mode        . eglot-ensure)
         (python-ts-mode     . eglot-ensure)
         (js-ts-mode         . eglot-ensure)
         (tsx-ts-mode        . eglot-ensure)
         (typescript-ts-mode . eglot-ensure)
         (go-ts-mode         . eglot-ensure)
         (rust-ts-mode       . eglot-ensure)
         (yaml-ts-mode       . eglot-ensure)
         (json-ts-mode       . eglot-ensure)))

;;; ---------------- 保存时格式化 ----------------
(use-package apheleia
  :ensure t
  :hook ((prog-mode     . apheleia-mode)
         (markdown-mode . apheleia-mode))
  :init
  (setq apheleia-formatters-respect-fill-column nil)
  :config
  ;; 显式声明用到的格式化器，避免依赖内置映射的名字
  (setf (alist-get 'ruff apheleia-formatters)
        '("ruff" "format" "--stdin-filename" filepath "-"))
  (setf (alist-get 'sqlfluff apheleia-formatters)
        '("sqlfluff" "format" "-" "--dialect" "ansi"))
  (setf (alist-get 'prettier apheleia-formatters)
        '("prettier" "--stdin-filepath" filepath))

  (setf (alist-get 'python-mode apheleia-mode-alist) 'ruff)
  (setf (alist-get 'python-ts-mode apheleia-mode-alist) 'ruff)
  (setf (alist-get 'sql-mode apheleia-mode-alist) 'sqlfluff)
  (setf (alist-get 'json-mode apheleia-mode-alist) 'prettier)
  (setf (alist-get 'json-ts-mode apheleia-mode-alist) 'prettier)
  (setf (alist-get 'markdown-mode apheleia-mode-alist) 'prettier))

;;; ---------------- Python ----------------
(use-package python
  :ensure nil
  :init
  (setq python-indent-offset 4
        python-shell-interpreter "python3"
        python-shell-completion-native-enable nil)
  :hook ((python-mode . (lambda () (setq-local fill-column 88)))
         (inferior-python-mode . (lambda () (setq-local truncate-lines t)))))

;;; ---------------- SQL ----------------
;; 数据开发主力模式：Hive/MaxCompute 语法接近，先按 hive 处理
(use-package sql
  :ensure nil
  :init
  (setq sql-product 'hive
        sql-highlight-oracle-keywords nil
        sql-indent-offset 2
        sql-send-terminator t)
  :config
  ;; 常用连接示例，改成自己的环境即可
  (setq sql-connection-alist
        '((dev
           (sql-product 'hive)
           (sql-server "127.0.0.1")
           (sql-port 10000)
           (sql-user "dev")
           (sql-database "default")))))

;;; ---------------- Markdown / 文档 ----------------
(use-package markdown-mode
  :ensure t
  :mode (("\\.md\\'"   . markdown-mode)
         ("\\.markdown\\'" . markdown-mode))
  :init
  (setq markdown-command "pandoc"
        markdown-fontify-code-blocks-natively t))

;;; ---------------- 配置自身：打开 elisp 时缩进 2 空格 ----------------
(add-hook 'emacs-lisp-mode-hook
          (lambda () (setq-local indent-tabs-mode nil)))

(provide 'init-prog)
;;; init-prog.el ends here