;;; init-window.el --- 窗口管理 -*- lexical-binding: t; -*-

;;; Commentary:
;; 日常窗口操作集中到 C-c w 一个菜单里（transient 内置，首次使用才加载）。
;; 另外调了分屏阈值和 display-buffer 规则，让帮助、编译结果有固定落点，
;; 不会随机把当前 buffer 挤走。
;;
;; 编号规则：窗口按"从上到下、从左到右"编 1..N，和视觉一致。

;;; Code:

;; 编译期需要 transient 的宏才能正确展开菜单定义；运行期仍然延迟加载。
(eval-when-compile (require 'transient nil t))
(declare-function transient-prefix "transient")
(declare-function transient-setup "transient")

;;; ---------------- 分屏行为 ----------------
(setq split-width-threshold 90      ; 太窄就不左右分，避免挤成条
      split-height-threshold 30     ; 太矮就不上下分
      window-combination-resize t   ; 分屏时平分空间，而不是只缩当前窗口
      window-resize-pixelwise t     ; 拖动分隔线按像素走，跨字体大小更准
      even-window-sizes 'height-only
      switch-to-buffer-preserve-window-point t)

;; 窗口布局可以撤销/重做
(winner-mode 1)

;;; ---------------- 基础命令 ----------------

(defun sorvin/window-sorted ()
  "按从上到下、从左到右的顺序返回窗口列表。"
  (sort (window-list nil 'nomini)
        (lambda (a b)
          (let ((ea (window-edges a))
                (eb (window-edges b)))
            (or (< (nth 1 ea) (nth 1 eb))
                (and (= (nth 1 ea) (nth 1 eb))
                     (< (nth 0 ea) (nth 0 eb))))))))

(defun sorvin/window-number (&optional window)
  "返回 WINDOW（默认当前窗口）的空间编号，从 1 开始。"
  (1+ (or (seq-position (sorvin/window-sorted)
                        (or window (selected-window)))
          0)))

(defun sorvin/window-select-by-number (n)
  "选中第 N 个窗口（按空间顺序编号）。"
  (interactive "n窗口编号: ")
  (let ((windows (sorvin/window-sorted)))
    (if (or (< n 1) (> n (length windows)))
        (user-error "没有第 %d 个窗口，当前共 %d 个" n (length windows))
      (select-window (nth (1- n) windows)))))

;; 9 个直接命令，给 SPC 1..9 用（数字键没法直接带参数给 interactive）
(dolist (n (number-sequence 1 9))
  (defalias (intern (format "sorvin/window-%d" n))
    `(lambda () (interactive) (sorvin/window-select-by-number ,n))
    (format "切到第 %d 个窗口（按屏幕位置编号）。" n)))

(defun sorvin/split-right-and-focus ()
  "向右分屏并切到新窗口。"
  (interactive)
  (select-window (split-window-right)))

(defun sorvin/split-below-and-focus ()
  "向下分屏并切到新窗口。"
  (interactive)
  (select-window (split-window-below)))

(defun sorvin/delete-window-safely ()
  "关闭当前窗口；只剩一个窗口时提示，不误关 frame。"
  (interactive)
  (if (= 1 (length (window-list nil 'nomini)))
      (user-error "只有一个窗口；要关 buffer 用 C-x k")
    (delete-window)))

(defun sorvin/window-maximize-width ()
  "把当前窗口横向拉到最大（其他窗口压到最小宽度）。"
  (interactive)
  (dotimes (_ 200)
    (ignore-errors (enlarge-window-horizontally 1))))

(defun sorvin/window-maximize-height ()
  "把当前窗口纵向拉到最大。"
  (interactive)
  (dotimes (_ 200)
    (ignore-errors (enlarge-window 1))))

(defun sorvin/window-swap-with-next ()
  "与下一个窗口交换内容（含光标和滚动位置）。"
  (interactive)
  (let ((other (next-window nil 'nomini)))
    (if (eq other (selected-window))
        (user-error "只有一个窗口")
      (window-swap-states (selected-window) other)
      (select-window other))))

(defun sorvin/window-move-buffer-to-next ()
  "把当前 buffer 放到下一个窗口，并把光标跟过去。"
  (interactive)
  (let ((other (next-window nil 'nomini)))
    (if (eq other (selected-window))
        (user-error "只有一个窗口")
      (set-window-buffer other (current-buffer))
      (select-window other))))

;;; ---------------- 按项目保存窗口布局 ----------------
;; 布局按"项目根目录"存一份，用 window-state-get 的可写形式（buffer 存名字），
;; 所以重启 Emacs 之后也能还原，不依赖 buffer 是否还在内存里。

(defconst sorvin/window-layout-file
  (expand-file-name "window-layouts.eld"
                    (expand-file-name "var" user-emacs-directory))
  "窗口布局的持久化文件。")

(defvar sorvin/window-layouts nil "项目标识到布局的映射。")
(defvar sorvin/window-layouts-loaded nil "布局文件是否已读取。")

(defun sorvin/window-layout--load ()
  "读取布局表，只读一次。"
  (unless sorvin/window-layouts-loaded
    (setq sorvin/window-layouts
          (when (file-exists-p sorvin/window-layout-file)
            (with-temp-buffer
              (insert-file-contents sorvin/window-layout-file)
              (goto-char (point-min))
              (ignore-errors (read (current-buffer)))))
          sorvin/window-layouts-loaded t))
  sorvin/window-layouts)

(defun sorvin/window-layout--write ()
  "把布局表写回磁盘。"
  (let ((dir (file-name-directory sorvin/window-layout-file)))
    (unless (file-exists-p dir) (make-directory dir t)))
  (with-temp-file sorvin/window-layout-file
    (insert ";; 由 sorvin-emacs 自动生成，可安全删除\n")
    (let ((print-length nil)
          (print-level nil))
      (prin1 sorvin/window-layouts (current-buffer)))))

(defun sorvin/window-layout-key ()
  "返回当前 buffer 所属项目的标识，作为布局的键。"
  (let ((root (or (locate-dominating-file default-directory ".git")
                  default-directory)))
    (file-name-as-directory (expand-file-name root))))

(defun sorvin/window-layout-save (&optional quiet)
  "把当前 frame 的窗口布局存到当前项目下。
QUIET 非空时不打印消息（退出 Emacs 时用）。"
  (interactive)
  (let* ((key (sorvin/window-layout-key))
         (entry (list :state (window-state-get (frame-root-window) t)
                      :windows (length (window-list nil 'nomini))
                      :time (current-time))))
    (sorvin/window-layout--load)
    (setf (alist-get key sorvin/window-layouts nil nil #'equal) entry)
    (sorvin/window-layout--write)
    (unless quiet
      (message "已保存布局：%s（%d 个窗口）" key (plist-get entry :windows)))))

(defun sorvin/window-layout-restore ()
  "恢复当前项目保存过的窗口布局。"
  (interactive)
  (let* ((key (sorvin/window-layout-key))
         (entry (alist-get key (sorvin/window-layout--load) nil nil #'equal)))
    (unless entry
      (user-error "还没有为 %s 保存过布局" key))
    (delete-other-windows)
    (window-state-put (plist-get entry :state) (frame-root-window) 'safe)
    (message "已恢复布局：%s（%d 个窗口）"
             key (length (window-list nil 'nomini)))))

(defun sorvin/window-layout-delete ()
  "删除当前项目的布局记录。"
  (interactive)
  (let ((key (sorvin/window-layout-key)))
    (sorvin/window-layout--load)
    (if (assoc key sorvin/window-layouts)
        (progn
          (setq sorvin/window-layouts
                (assoc-delete-all key sorvin/window-layouts))
          (sorvin/window-layout--write)
          (message "已删除布局：%s" key))
      (message "%s 没有保存过布局" key))))

(defun sorvin/window-layout-list ()
  "列出所有保存过布局的项目。"
  (interactive)
  (let ((layouts (sorvin/window-layout--load)))
    (if (null layouts)
        (message "还没有保存过任何布局")
      (message "%s"
               (mapconcat
                (lambda (cell)
                  (format "  %s  %d 窗  %s"
                          (car cell)
                          (or (plist-get (cdr cell) :windows) 0)
                          (format-time-string "%m-%d %H:%M"
                                              (plist-get (cdr cell) :time))))
                layouts "\n")))))

;; 退出时自动存一份，下次进来按 l 就能还原
(add-hook 'kill-emacs-hook
          (lambda ()
            (ignore-errors
              (when (window-list nil 'nomini)
                (sorvin/window-layout-save t)))))

;;; ---------------- C-c w 菜单 ----------------
;; transient 是内置包，但加载有成本，所以菜单本身延迟到第一次调用。

(declare-function sorvin/window--menu "init-window")

(defun sorvin/window-menu ()
  "打开窗口管理菜单。"
  (interactive)
  (require 'transient)
  (call-interactively #'sorvin/window--menu))

(with-eval-after-load 'transient
  (transient-define-prefix sorvin/window--menu ()
    "窗口管理"
    [["分屏"
      ("s" "向右分屏" sorvin/split-right-and-focus)
      ("v" "向下分屏" sorvin/split-below-and-focus)
      ("o" "合并为单窗口" delete-other-windows)]
     ["切换"
      ("w" "下一个窗口" other-window)
      ("n" "按编号选择" sorvin/window-select-by-number)
      ("<left>"  "向左" windmove-left)
      ("<right>" "向右" windmove-right)
      ("<up>"    "向上" windmove-up)
      ("<down>"  "向下" windmove-down)]
     ["调整"
      ("=" "等高" balance-windows)
      ("|" "拉宽" sorvin/window-maximize-width)
      ("_" "拉高" sorvin/window-maximize-height)
      ("b" "交换内容" sorvin/window-swap-with-next)
      ("m" "把 buffer 移过去" sorvin/window-move-buffer-to-next)]
     ["布局"
      ("S" "保存当前布局" sorvin/window-layout-save)
      ("l" "恢复本项目布局" sorvin/window-layout-restore)
      ("D" "删除本项目布局" sorvin/window-layout-delete)
      ("L" "列出已保存项目" sorvin/window-layout-list)]
     ["其他"
      ("d" "关闭窗口" sorvin/delete-window-safely)
      ("u" "撤销布局" winner-undo)
      ("r" "重做布局" winner-redo)]]))

(global-set-key (kbd "C-c w") #'sorvin/window-menu)

;;; ---------------- 新窗口的落点 ----------------
;; 帮助固定停右侧；编译、grep、xref 结果固定停底部。不想要就注释掉这一段。

(add-to-list 'display-buffer-alist
             '("\\`\\*Help\\*"
               (display-buffer-reuse-window display-buffer-in-side-window)
               (side . right)
               (window-width . 0.32)
               (slot . 0)))

(add-to-list 'display-buffer-alist
             '("\\`\\*\\(compilation\\|grep\\|xref\\|Occur\\)\\*"
               (display-buffer-reuse-window display-buffer-in-direction)
               (direction . below)
               (window-height . 0.3)))

(provide 'init-window)
;;; init-window.el ends here