;;; init-holo.el --- holo-layer：Qt 覆盖层，功能按需开启 -*- lexical-binding: t; -*-

;; 说明
;; ====
;; holo-layer 不在 MELPA，用 package-vc 从 GitHub 装（和 lazycat-theme 一样）：
;;   M-x package-vc-install RET https://github.com/manateelazycat/holo-layer
;;
;; 它跑一个常驻 Python + Qt 进程，自己开透明窗口盖在 Emacs 上面画东西。
;; 这个模块的设计原则：*默认一个功能都不开，也不启动进程*；要用哪个在
;; SPC T h 的菜单里点，点开才拉起进程，全关就停掉，不留常驻开销。
;;
;; 为什么改了开关要重启进程：Python 侧每个插件模块都在 __init__ 里
;; 用 get_emacs_vars 读一次配置（见 plugin/window_border.py 等），
;; 之后不再回读。所以在 elisp 侧改变量不会生效，必须 kill + 重新 start。
;; 进程重启有 0.3s 左右的黑屏，所以这里把连续点击合并成一次（idle 0.4s 后再 apply）。
;;
;; 三条环境事实：
;; 1. 解释器用 `var/holo-venv'（继承 homebrew site-packages 的 venv），
;;    默认的 python3 在 GUI 里会解析到 /usr/bin/python3，那里没有 PyQt6。
;; 2. 别用原生全屏（⌃⌘F），README 写明 Mac 要 window mode，全屏后坐标错位。
;; 3. `holo-layer-hide-mode-line' 永远留 nil，它会把自绘模式行整套置空。
;;
;; 状态记在 `var/holo-layer.eld'，形如 ((indent-rainbow . t))。

;;; Code:

(require (quote transient))

(defvar sorvin/holo-state-file
  (expand-file-name "var/holo-layer.eld" user-emacs-directory)
  "holo-layer 功能开关状态文件。")

(defvar sorvin/holo-venv-python
  (expand-file-name "var/holo-venv/bin/python" user-emacs-directory)
  "holo-layer 用的解释器。缺 PyQt6 的 python3 都别用。")

(defconst sorvin/holo-features
  '((window-border    "窗口描边"          holo-layer-enable-window-border)
    (cursor-animation "光标拖尾"          holo-layer-enable-cursor-animation)
    (type-animation   "输入动画"          holo-layer-enable-type-animation)
    (indent-rainbow   "缩进彩虹"          holo-layer-enable-indent-rainbow)
    (place-info       "光标处信息（词典）" holo-layer-enable-place-info)
    (window-number    "窗口角大号数字"    holo-layer-enable-window-number-background))
  "功能表：(键 名称 变量)。键存状态文件，变量给 holo-layer 用。")

(defun sorvin/holo-available-p ()
  "holo-layer 是否可切：macOS + 解释器在 + 包已装。"
  (and (eq system-type 'darwin)
       (file-executable-p sorvin/holo-venv-python)
       (or (fboundp 'holo-layer-enable)
           (locate-library "holo-layer"))))

;;; 状态读写
(defvar sorvin/holo--state nil
  "((feature . t)) 形式的开关表，从状态文件读入。")

(defun sorvin/holo--load ()
  "读状态文件。旧版本存的是 t/nil 标量，不是 alist，按全关处理。"
  (setq sorvin/holo--state
        (when (file-exists-p sorvin/holo-state-file)
          (with-temp-buffer
            (insert-file-contents sorvin/holo-state-file)
            (goto-char (point-min))
            (let ((v (ignore-errors (read (current-buffer)))))
              (and (consp v) v))))))

(defun sorvin/holo--save ()
  "写状态文件。"
  (make-directory (file-name-directory sorvin/holo-state-file) t)
  (with-temp-file sorvin/holo-state-file
    (prin1 sorvin/holo--state (current-buffer))
    (insert "\n")))

(defun sorvin/holo-feature-p (key)
  "功能 KEY 是否开着。"
  (eq t (cdr (assq key sorvin/holo--state))))

(defun sorvin/holo-any-on-p ()
  "是否有任何功能开着（决定要不要跑进程）。"
  (seq-some #'sorvin/holo-feature-p (mapcar #'car sorvin/holo-features)))

(defun sorvin/holo-process-live-p ()
  "Python 进程是否活着。"
  (and (boundp 'holo-layer-epc-process)
       (ignore-errors (holo-layer-epc-live-p holo-layer-epc-process))
       t))

;;; 落地：把开关表作用到进程上
(defun sorvin/holo--sync-vars ()
  "把状态表写进 holo-layer 的 defcustom 变量。"
  (dolist (f sorvin/holo-features)
    (set (nth 2 f) (sorvin/holo-feature-p (car f)))))

(defvar sorvin/holo--dirty nil
  "菜单里改过开关但还没落地。")

(defun sorvin/holo-apply ()
  "按当前开关表(重)配置 holo-layer：有开的就重启进程，全关就停掉。
进程起来前先 disable（按旧值摘 hook）再改值，避免 hook 残留。"
  (interactive)
  (setq sorvin/holo--dirty nil)
  (unless (sorvin/holo-available-p)
    (user-error "holo-layer 不可用：需要 macOS + %s + 已安装的包"
                sorvin/holo-venv-python))
  (require 'holo-layer)
  (when (sorvin/holo-process-live-p)
    (ignore-errors (holo-layer-disable))
    (ignore-errors (holo-layer-kill-process)))
  (sorvin/holo--sync-vars)
  (if (sorvin/holo-any-on-p)
      (progn
        (holo-layer-enable)
        (holo-layer-start-process)
        (message "holo-layer 已启动：%s"
                 (mapconcat (lambda (f) (nth 1 f))
                            (seq-filter (lambda (f) (sorvin/holo-feature-p (car f)))
                                        sorvin/holo-features)
                            "、")))
    (message "holo-layer 已停止（没有开着的功能）")))

(defun sorvin/holo--on-exit ()
  "菜单退出时统一落地：连点几个开关只重启一次进程。"
  (when sorvin/holo--dirty
    (condition-case err
        (sorvin/holo-apply)
      (error (message "holo-layer 应用失败：%S" err)))))

(add-hook 'transient-exit-hook #'sorvin/holo--on-exit)

(defun sorvin/holo-toggle-feature (key)
  "翻转功能 KEY，写盘，并安排落地。返回翻转后的状态。"
  (let ((on (not (sorvin/holo-feature-p key))))
    (setf (alist-get key sorvin/holo--state) on)
    (sorvin/holo--save)
    (setq sorvin/holo--dirty t)
    on))

(defun sorvin/holo-stop-all ()
  "全部关掉并停止进程。"
  (interactive)
  (setq sorvin/holo--state nil)
  (sorvin/holo--save)
  (sorvin/holo-apply))

(defun sorvin/holo-restart ()
  "重启 Python 进程（改了 Python 侧，或画面卡住时）。"
  (interactive)
  (unless (sorvin/holo-any-on-p)
    (user-error "没有开着的功能，不用重启"))
  (sorvin/holo-apply))

;;; 配置项：全部默认关
(use-package holo-layer
  :if (and (eq system-type 'darwin)
           (file-executable-p sorvin/holo-venv-python))
  :defer t
  :init
  (setq holo-layer-python-command sorvin/holo-venv-python
        holo-layer-active-window-color "#51afef"
        holo-layer-inactive-window-color "#3f444a"
        ;; 模式行是自绘的（含窗口编号），绝不让它接管
        holo-layer-hide-mode-line nil
        ;; 六个功能一律默认关，由 SPC T h 菜单按需打开
        holo-layer-enable-window-border nil
        holo-layer-enable-cursor-animation nil
        holo-layer-enable-type-animation nil
        holo-layer-enable-indent-rainbow nil
        holo-layer-enable-place-info nil
        holo-layer-enable-window-number-background nil))

;;; 菜单
(defmacro sorvin/holo--def-toggle (name key label)
  "生成一个切换菜单项：NAME 命令名，KEY 功能键，LABEL 菜单文字。"
  `(transient-define-suffix ,name ()
     :transient t
     :description (lambda ()
                    (format "%s %s"
                            (if (sorvin/holo-feature-p ',key) "●" "○")
                            ,label))
     (interactive)
     (sorvin/holo-toggle-feature ',key)))

(sorvin/holo--def-toggle sorvin/holo-toggle-window-border window-border "窗口描边")
(sorvin/holo--def-toggle sorvin/holo-toggle-cursor-animation cursor-animation "光标拖尾")
(sorvin/holo--def-toggle sorvin/holo-toggle-type-animation type-animation "输入动画")
(sorvin/holo--def-toggle sorvin/holo-toggle-indent-rainbow indent-rainbow "缩进彩虹")
(sorvin/holo--def-toggle sorvin/holo-toggle-place-info place-info "光标处信息（词典）")
(sorvin/holo--def-toggle sorvin/holo-toggle-window-number window-number "窗口角大号数字")

(transient-define-prefix sorvin/holo-menu ()
  "holo-layer 功能开关。点开任意一项才启动进程，全关就停。"
  [:description
   (lambda ()
     (format "holo-layer  进程：%s   %s"
             (if (sorvin/holo-process-live-p) "运行中" "未运行")
             (if (sorvin/holo-any-on-p) "" "（全关）")))]
  ["功能（●开 ○关，按一下切换；改完自动重启进程）"
   ("b" sorvin/holo-toggle-window-border)
   ("c" sorvin/holo-toggle-cursor-animation)
   ("t" sorvin/holo-toggle-type-animation)
   ("i" sorvin/holo-toggle-indent-rainbow)
   ("p" sorvin/holo-toggle-place-info)
   ("n" sorvin/holo-toggle-window-number)]
  ["进程"
   ("r" "重启进程" sorvin/holo-restart)
   ("x" "全部关闭并停止" sorvin/holo-stop-all)
   ("q" "关闭菜单" transient-quit-all)])

;;; 启动：只有上次留着开着的功能才拉进程；全关就完全不碰
(defun sorvin/holo--startup ()
  "启动后 idle 再拉起 holo-layer（若上次有功能开着）。"
  (when (and (sorvin/holo-available-p)
             (sorvin/holo-any-on-p)
             (not (sorvin/holo-process-live-p)))
    (condition-case err
        (sorvin/holo-apply)
      (error (message "holo-layer 启动失败：%S" err)))))

(sorvin/holo--load)
(run-with-idle-timer 1.5 nil #'sorvin/holo--startup)

(provide 'init-holo)
;;; init-holo.el ends here