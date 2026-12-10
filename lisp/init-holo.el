;;; init-holo.el --- holo-layer：Qt 覆盖层（窗口描边、光标动画等） -*- lexical-binding: t; -*-

;; 说明
;; ====
;; holo-layer 不在 MELPA，用 package-vc 从 GitHub 装（和 lazycat-theme 一样）：
;;   M-x package-vc-install RET https://github.com/manateelazycat/holo-layer
;;
;; 它跑一个常驻 Python + Qt 进程，自己开透明窗口盖在 Emacs 上面画东西，
;; 所以三件事必须钉死：
;;
;; 1. 解释器。默认 `python3` 在 GUI 环境里会解析到 /usr/bin/python3，那里没有 PyQt6。
;;    这里用一个继承 homebrew site-packages 的 venv：`var/holo-venv`
;;    （var/ 已被 gitignore）。重建方法见 README 的「holo-layer」一节。
;; 2. 启动时机。进程拉起 + Qt 初始化要几百毫秒，不能进启动路径：
;;    包本身延迟加载，只在 idle 1.5s 后才 require + enable。
;; 3. 窗口模式。macOS 上原生全屏（⌃⌘F）会让 overlay 坐标对不上，
;;    用启动时的最大化就够了，别进原生全屏（自带 window-state-change 兜底）。
;;
;; 开关状态持久化在 `var/holo-layer.eld'，SPC T h 切换。

;;; Code:

(defvar sorvin/holo-state-file
  (expand-file-name "var/holo-layer.eld" user-emacs-directory)
  "holo-layer 开关状态文件。")

(defvar sorvin/holo-venv-python
  (expand-file-name "var/holo-venv/bin/python" user-emacs-directory)
  "holo-layer 用的解释器。缺 PyQt6 的 python3 都别用。")

(defun sorvin/holo-available-p ()
  "holo-layer 是否可切：macOS + 解释器在 + 包已装。"
  (and (eq system-type 'darwin)
       (file-executable-p sorvin/holo-venv-python)
       (or (fboundp 'holo-layer-enable)
           (locate-library "holo-layer"))))

(defun sorvin/holo-enabled-p ()
  "读 `sorvin/holo-state-file'；没记录过就按关处理。"
  (and (file-exists-p sorvin/holo-state-file)
       (with-temp-buffer
         (insert-file-contents sorvin/holo-state-file)
         (goto-char (point-min))
         (eq t (read (current-buffer))))))

(defun sorvin/holo-remember (on)
  "把开关状态 ON 写回状态文件。"
  (make-directory (file-name-directory sorvin/holo-state-file) t)
  (with-temp-file sorvin/holo-state-file
    (prin1 on (current-buffer))
    (insert "\n")))

;;; 配置项：package 加载前先 setq，defcustom 不会再覆盖
(use-package holo-layer
  :if (and (eq system-type 'darwin)
           (file-executable-p sorvin/holo-venv-python))
  :defer t
  :init
  (setq holo-layer-python-command sorvin/holo-venv-python
        ;; 默认全关的功能里只开窗口描边；其余按需 M-x customize-group holo-layer
        holo-layer-enable-window-border t
        holo-layer-active-window-color "#51afef"
        holo-layer-inactive-window-color "#3f444a"
        ;; 模式行是自绘的（含窗口编号），不许它接管
        holo-layer-hide-mode-line nil
        holo-layer-enable-cursor-animation nil
        holo-layer-enable-type-animation nil
        holo-layer-enable-indent-rainbow nil
        holo-layer-enable-place-info nil
        holo-layer-enable-window-number-background nil))

;;; 延迟启动：idle 1.5s 后再 require + enable，不进启动路径
(defun sorvin/holo-enable-later ()
  "开启 holo-layer（若上次退出时是开着的）。"
  (when (and (sorvin/holo-available-p)
             (sorvin/holo-enabled-p)
             (not (and (boundp 'holo-layer-epc-process)
                       (holo-layer-epc-live-p holo-layer-epc-process))))
    (condition-case err
        (progn
          (require 'holo-layer)
          (holo-layer-enable)
          ;; enable 只是挂 hook，进程要等下一个命令才起；这里直接拉起来
          (holo-layer-start-process)
          (message "holo-layer 已启动"))
      (error (message "holo-layer 启动失败：%S" err)))))

(run-with-idle-timer 1.5 nil #'sorvin/holo-enable-later)

;;; 手动开关
(defun sorvin/holo-toggle ()
  "开/关 holo-layer，并记住选择（下次启动沿用）。"
  (interactive)
  (unless (sorvin/holo-available-p)
    (user-error "holo-layer 不可用：需要 macOS + %s + 已装的包"
                sorvin/holo-venv-python))
  (require 'holo-layer)
  (if (holo-layer-epc-live-p holo-layer-epc-process)
      (progn
        (holo-layer-disable)
        (holo-layer-kill-process)
        (sorvin/holo-remember nil)
        (message "holo-layer 已关闭（下次启动不再加载）"))
    (holo-layer-enable)
    (holo-layer-start-process)
    (sorvin/holo-remember t)
    (message "holo-layer 已开启（下次启动自动加载）")))

(defun sorvin/holo-restart ()
  "重启 holo-layer 的 Python 进程（改了 Python 侧或用着卡住时）。"
  (interactive)
  (unless (sorvin/holo-available-p)
    (user-error "holo-layer 不可用"))
  (require 'holo-layer)
  (holo-layer-restart-process)
  (message "holo-layer 进程已重启"))

(provide 'init-holo)
;;; init-holo.el ends here