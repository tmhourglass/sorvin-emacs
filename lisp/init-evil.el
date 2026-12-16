;;; init-evil.el --- evil 模态编辑 + SPC leader -*- lexical-binding: t; -*-

;;; Commentary:
;; 三块内容：
;;   1. evil 本体：模态编辑，保留 Emacs 原生前缀（C-c / C-x / M-x 照旧）
;;   2. evil-collection：只挑 magit / dired / help / info 四个模式适配，
;;      不用 'all —— 装得越多，越容易和包自己的文档对不上
;;   3. general 定义 SPC leader（只在 normal/visual/motion 生效，
;;      insert 状态里空格仍是普通空格，不影响打字）
;;
;; 启动开销实测：require evil 0.06s + evil-collection 初始化 0.04s ≈ 0.1s。
;;
;; 注意：本模块必须最后加载，因为它要覆盖 dashboard 的单键绑定。

;;; Code:

;; general 的 definer 是个宏，定义它必须发生在「编译期」，
;; 否则字节编译后的 (sorvin/leader ...) 会被当成普通函数调用，
;; 运行时报 Invalid function: sorvin/leader。
(eval-and-compile
  (require 'general))

;;; ---------------- evil 本体 ----------------
(use-package evil
  :ensure t
  :demand t
  :init
  ;; 以下选项必须在 evil 加载前设置，之后再改无效
  (setq evil-want-integration t      ; 保留 Emacs 原生键位（C-c/C-x/M-x 不被抢）
        evil-want-keybinding nil     ; 不启用 evil 自带的全局按键包
        evil-want-C-u-scroll t       ; C-u 半屏上滚，符合 vim 习惯
        evil-want-C-w-delete t       ; insert 状态 C-w 删词，同 vim
        evil-undo-system 'undo-redo  ; Emacs 29+ 原生 redo，省掉 undo-tree
        evil-split-window-below t
        evil-vsplit-window-right t
        evil-cross-lines t           ; h/l 可以跨行移动
        evil-respect-visual-line-mode t)
  :config
  (evil-mode 1)
  ;; vim 里空格等同于 l（evil 绑了 evil-forward-char）。
  ;; 要让空格当 leader，必须先腾出这三个 state map 里的 SPC；
  ;; 前进/后退仍用 l / h，不受影响。
  (dolist (map '(evil-motion-state-map evil-normal-state-map evil-visual-state-map))
    (when (boundp map)
      (define-key (symbol-value map) (kbd "SPC") nil))))

;;; ---------------- 模式适配 ----------------
(use-package evil-collection
  :ensure t
  :demand t
  :after evil
  :init
  (setq evil-collection-setup-minibuffer nil     ; minibuffer 保持原生
        evil-collection-want-find-file-commands nil)
  :config
  (evil-collection-init '(magit dired help info)))

;;; ---------------- 终端里保持 Emacs 状态 ----------------
;; 否则 ESC / i / 空格会先被 evil 吃掉，vim、zellij、pi 都用不了
(add-hook 'vterm-mode-hook #'evil-emacs-state)
(add-hook 'eat-mode-hook #'evil-emacs-state)
(add-hook 'shell-mode-hook #'evil-emacs-state)

;;; ---------------- 欢迎界面 ----------------
;; evil 的 normal 状态优先级高于 local map，会把 dashboard 的 f/r/p/a/t/g/q
;; 全部抢走（f=find-char、r=replace、p=paste、a=insert……）。
;; 用 buffer-local 的 state 键位把原意抢回来。
(defun sorvin/dashboard-evil-keys ()
  "让欢迎界面的原生单键在 evil normal 状态下继续生效。"
  (when (bound-and-true-p evil-mode)
    (evil-local-set-key 'normal (kbd "q") #'quit-window)
    (evil-local-set-key 'normal (kbd "g") #'sorvin/dashboard-refresh)
    (evil-local-set-key 'normal (kbd "f") #'consult-find)
    (evil-local-set-key 'normal (kbd "r") #'consult-recent-file)
    (evil-local-set-key 'normal (kbd "p") #'project-switch-project)
    (evil-local-set-key 'normal (kbd "a") #'org-agenda)
    (evil-local-set-key 'normal (kbd "t") #'sorvin/vterm-here)
    (evil-local-set-key 'normal (kbd "P") #'sorvin/run-pi)
    (evil-local-set-key 'normal (kbd "?") #'describe-mode)))

(add-hook 'sorvin/dashboard-mode-hook #'sorvin/dashboard-evil-keys)

;;; ---------------- which-key：leader 的下一层提示 ----------------
(use-package which-key
  :ensure t
  :demand t
  :init
  (setq which-key-idle-delay 0.4
        which-key-idle-secondary-delay 0.05
        which-key-add-column-padding 1
        which-key-max-description-length 28
        which-key-separator " → "
        which-key-prefix-prefix "+")
  :config
  (which-key-mode 1))

;;; ---------------- SPC leader ----------------
(use-package general
  :ensure t
  :demand t)

(eval-and-compile
  (general-create-definer sorvin/leader
    :keymaps '(normal visual motion)   ; 只在这些状态生效，insert 不受影响
    :prefix "SPC"))

;;; ---------------- 字号：直接按 = - 0 ----------------
;; 不挂 leader，避免每次都要先敲 SPC。
;; = 和 - 在 normal 里分别是 evil-indent 和上一行，牺牲掉影响不大；
;; 0 是 vim 的行首，所以交给 sorvin/zero-key 分流（缩放中复位，否则行首）。
(general-define-key
 :states '(normal visual)
 "=" #'text-scale-increase
 "-" #'text-scale-decrease
 "0" #'sorvin/zero-key)

(sorvin/leader
  ;; 数字：直接切窗口，编号就是模式行最前面那个数
  "1" #'sorvin/window-1
  "2" #'sorvin/window-2
  "3" #'sorvin/window-3
  "4" #'sorvin/window-4
  "5" #'sorvin/window-5
  "6" #'sorvin/window-6
  "7" #'sorvin/window-7
  "8" #'sorvin/window-8
  "9" #'sorvin/window-9

  ;; 最高频
  "SPC" #'execute-extended-command
  "."   #'find-file
  ","   #'consult-buffer
  "x"   #'embark-act

  ;; 文件
  "f" '(:ignore t :which-key "文件")
  "ff" #'find-file
  "fe" #'sorvin/open-init            ; 本配置的 init.el
  "fE" #'sorvin/open-early-init      ; 改字体、主题加载顺序才动它
  "fr" #'consult-recent-file
  "fs" #'save-buffer
  "fS" #'write-file
  "fd" #'dired-jump                 ; 当前文件所在目录，dired 打开
  "fy" (lambda () (interactive)
         (if-let ((path (or buffer-file-name default-directory)))
             (progn (kill-new path) (message "已复制：%s" path))
           (user-error "当前 buffer 没有对应文件")))

  ;; buffer
  "b" '(:ignore t :which-key "buffer")
  "bb" #'consult-buffer
  "bd" #'kill-current-buffer
  "bi" #'ibuffer
  "bR" #'revert-buffer
  "bf" #'sorvin/reveal-in-finder    ; 当前 buffer 的目录，Finder 打开

  ;; 搜索
  "s" '(:ignore t :which-key "搜索")
  "ss" #'consult-line               ; 输入后按 C-l 用标号选候选
  "sp" #'consult-ripgrep            ; 全文搜索，项目里自动用项目根
  "si" #'consult-imenu

  ;; 项目
  "p" '(:ignore t :which-key "项目")
  "pp" #'project-switch-project
  "pf" #'project-find-file
  "pb" #'project-switch-to-buffer
  "pg" #'consult-ripgrep
  "pc" #'project-compile
  "pk" #'project-kill-buffers

  ;; git
  "g" '(:ignore t :which-key "git")
  "gg" #'magit-status
  "gG" #'magit-dispatch
  "gl" #'magit-log-current
  "gb" #'magit-blame
  "gd" #'magit-diff

  ;; 窗口（复用已有的 transient 菜单）
  "w" #'sorvin/window-menu

  ;; 终端
  "t" '(:ignore t :which-key "终端")
  "tt" #'sorvin/vterm-here
  "tp" #'sorvin/run-pi
  "te" #'eat
  "ts" #'shell

  ;; org
  "o" '(:ignore t :which-key "org")
  "oa" #'org-agenda
  "oc" #'org-capture
  "ol" #'org-store-link

  ;; 外观：主题 / 非当前窗口压暗
  "T" '(:ignore t :which-key "外观")
  "Tt" #'sorvin/switch-theme
  "Tn" #'sorvin/toggle-appearance
  "Ta" #'sorvin/follow-system-appearance
  "Td" #'sorvin/dimmer-toggle
  "Th" #'sorvin/holo-menu
  "TH" #'sorvin/holo-restart

  ;; 书签
  "B" '(:ignore t :which-key "书签")
  "Bs" #'bookmark-set                  ; 回车即用文件名当书签名
  "Bj" #'consult-bookmark              ; 跳转，带内容预览
  "Bl" #'bookmark-bmenu-list           ; 列表里可改、删、跳
  "Bd" #'bookmark-delete
  "Br" #'bookmark-rename

  ;; 帮助
  "h" '(:ignore t :which-key "帮助")
  "hf" #'describe-function
  "hv" #'describe-variable
  "hk" #'describe-key
  "hm" #'describe-mode
  "hb" #'embark-bindings

  ;; 其他
  "d" #'sorvin/dashboard
  "r" #'sorvin/reload-config
  "q" '(:ignore t :which-key "退出")
  "qq" #'save-buffers-kill-terminal
  "qr" #'restart-emacs)

(provide 'init-evil)
;;; init-evil.el ends here
