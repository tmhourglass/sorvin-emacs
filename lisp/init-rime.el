;;; init-rime.el --- Rime 输入法（emacs-rime） -*- lexical-binding: t; -*-

;; 与系统的鼠须管共用同一套方案（魔然 moran），但用户目录是独立的：
;; LevelDB 的用户词典有独占锁，两个进程同时开 ~/Library/Rime 会报
;; "LOCK: Resource temporarily unavailable"，所以这里只软链方案文件，
;; build / *.userdb / sync 各自一份。
;;
;; 动态模块已编译在 elpa/rime-*/librime-emacs.dylib。换 Emacs 版本或
;; 升级 brew 的 librime 后，M-x rime-compile-module 重编一次即可。
;;
;; 用法：进入 insert 状态自动接中文，回 normal 自动退回英文；
;; prog-mode、终端、源码块里始终走英文，中文正文里照常输入。
;; 想在代码里或 *scratch* 里打中文，按 C-\ 手动开，这个开关无视上述限制。

;;; Code:

(defconst sorvin/rime-source-dir (expand-file-name "~/config/input-method/moran/")
  "鼠须管的用户目录（魔然方案），只读地取方案文件。")

(defconst sorvin/rime-user-dir (expand-file-name "var/rime/" user-emacs-directory)
  "emacs-rime 自己的用户目录。")

(defun sorvin/rime-prepare-user-dir ()
  "把方案文件软链进 emacs-rime 的独立用户目录。
不链 build（各编各的）、*.userdb（LevelDB 独占锁）、sync（词库同步分开）。"
  (when (file-directory-p sorvin/rime-source-dir)
    (make-directory sorvin/rime-user-dir t)
    (dolist (f (directory-files sorvin/rime-source-dir t "\\`[^.]"))
      (let ((name (file-name-nondirectory f)))
        (unless (or (member name '("build" "sync"))
                    (string-suffix-p ".userdb" name))
          (let ((target (expand-file-name name sorvin/rime-user-dir)))
            (unless (or (file-exists-p target) (file-symlink-p target))
              (make-symbolic-link f target t))))))))

(sorvin/rime-prepare-user-dir)

(use-package rime
  :ensure t
  :defer nil
  :init
  (setq rime-user-data-dir sorvin/rime-user-dir
        rime-share-data-dir "/Library/Input Methods/Squirrel.app/Contents/SharedSupport"
        rime-librime-root "/opt/homebrew/opt/librime"
        rime-emacs-module-header-root "/Applications/Emacs.app/Contents/Resources/include"

        default-input-method "rime"

        ;; 候选用 posframe 浮窗，不占 echo area，也不阻塞键盘
        rime-show-candidate 'posframe
        rime-posframe-style 'vertical
        rime-posframe-properties
        (list :internal-border-width 6
              :background "#2b2b2b"
              :foreground "#e6e6e6")

        ;; 模拟左 Shift 的键码让 librime 切 ascii 模式；实际按的键是 s-e
        rime-inline-ascii-trigger 'shift-l

        ;; 这些场合透传英文：normal/visual 状态、紧跟英文字母之后、
        ;; 代码和源码块里、终端里
        rime-disable-predicates
        '(rime-predicate-evil-mode-p
          rime-predicate-after-ascii-char-p
          rime-predicate-prog-in-code-p
          rime-predicate-org-in-src-block-p
          rime-predicate-in-code-string-p
          (lambda () (derived-mode-p 'vterm-mode 'term-mode 'eshell-mode 'comint-mode))))
  :config
  (require 'posframe nil t)

  ;; 加载动态模块要读 100M+ 的 build，一秒多。空闲时预热一次，
  ;; 免得第一次进 insert 打字时卡一下；兜底再加一个普通定时器。
  (defvar sorvin/rime-warmed nil)
  (defun sorvin/rime-warmup ()
    "空闲预热 rime 引擎，只做一次。"
    (unless (or sorvin/rime-warmed (bound-and-true-p rime--lib-loaded))
      (condition-case err
          (progn
            (rime--load-dynamic-module)
            (setq sorvin/rime-warmed t))
        (error (message "rime 预加载失败：%S" err)))))
  (run-with-idle-timer 2 nil #'sorvin/rime-warmup)
  (run-with-timer 10 nil #'sorvin/rime-warmup))

;;; 手动开关
;; 直接设这三个 buffer 局部量，不走 `activate-input-method'：
;; 后者会调用 rime 的激活钩子并顺带刷新候选显示，在非交互场景容易卡住。
(defun sorvin/rime-activate (&optional force)
  "在当前 buffer 启用 rime。
FORCE 非 nil 时无视 `rime-disable-predicates'，代码里也能打中文。"
  (unless (bound-and-true-p rime--lib-loaded)
    (rime--load-dynamic-module))
  (when force
    (setq-local rime-disable-predicates nil))
  (rime-mode 1)
  (setq-local current-input-method "rime")
  (setq-local input-method-function #'rime-input-method))

(defun sorvin/rime-deactivate ()
  "在当前 buffer 关闭 rime。
顺手把引擎内部的中英状态复位回中文，免得下次进 insert 还是英文。"
  (interactive)
  (when (and (bound-and-true-p rime--lib-loaded)
             (rime--ascii-mode-p))
    (rime--inline-ascii))
  (when (bound-and-true-p rime-mode)
    (rime-deactivate))
  (setq-local current-input-method nil)
  (kill-local-variable 'rime-disable-predicates))

(defun sorvin/rime-toggle-ascii ()
  "在 rime 内部切换中英，输入法本身不关。
想插一个英文词就按一次，打完全再按回来；回 normal 时也会自动复位成中文。"
  (interactive)
  (unless (bound-and-true-p rime--lib-loaded)
    (rime--load-dynamic-module))
  (rime--inline-ascii)
  (message "rime：%s" (if (rime--ascii-mode-p) "英文" "中文")))

;; s-e 切中英。只挂到 rime-mode-map，不动 global-map：
;; s-e 全局本来是 isearch-yank-kill，global-set-key 会把它顶掉。
;; 挂在 rime-mode-map 上，中文输入时才接管，退出输入法就还原。
(define-key rime-mode-map (kbd "s-e") #'sorvin/rime-toggle-ascii)

(defun sorvin/rime-toggle ()
  "手动切换 rime 中英文。
从英文切中文时会无视 predicates，所以在代码 buffer 和 *scratch* 里也能用。"
  (interactive)
  (if (equal current-input-method "rime")
      (sorvin/rime-deactivate)
    (sorvin/rime-activate t)))

(global-set-key (kbd "C-\\") #'sorvin/rime-toggle)

;;; evil：insert 接中文、normal 回英文
(defun sorvin/rime-insert-on ()
  "进入编辑状态时启用 rime。"
  (unless (equal current-input-method "rime")
    (condition-case err
        (sorvin/rime-activate)
      (error (message "rime 启用失败：%S" err)))))

(defun sorvin/rime-insert-off ()
  "回普通状态时关掉 rime，按键交给 evil。"
  (when (equal current-input-method "rime")
    (sorvin/rime-deactivate)))

(add-hook 'evil-insert-state-entry-hook #'sorvin/rime-insert-on)
(add-hook 'evil-normal-state-entry-hook #'sorvin/rime-insert-off)

(provide 'init-rime)
;;; init-rime.el ends here
