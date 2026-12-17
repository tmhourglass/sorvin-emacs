;;; init-dashboard.el --- 启动欢迎界面（零依赖） -*- lexical-binding: t; -*-

;;; Commentary:
;; 手写的 dashboard，不引入 dashboard.el 或图标字体：
;;   - 只在"启动时没有指定文件"的情况下出现（initial-buffer-choice）
;;   - 最近文件、项目、Org 待办都是即时扫描，成本可控
;;   - 所有颜色都继承自当前主题的语义 face，明暗切换不会花
;; 布局按字符宽度居中，中文字符按双宽计算，不会错位。

;;; Code:

(defgroup sorvin nil
  "sorvin-emacs 的自定义项。"
  :group 'convenience)

(defconst sorvin/dashboard-buffer-name "*sorvin-dashboard*")

(defcustom sorvin/dashboard-max-recent 7
  "欢迎界面显示的最近文件条数。"
  :type 'integer
  :group 'sorvin)

(defcustom sorvin/dashboard-max-projects 5
  "欢迎界面显示的项目条数。"
  :type 'integer
  :group 'sorvin)

(defcustom sorvin/dashboard-max-todos 5
  "欢迎界面显示的 Org 待办条数。"
  :type 'integer
  :group 'sorvin)

;;; ---------------- 专用 face ----------------
;; 全部用 :inherit 指向主题里已有的 face，modus 明/暗切换时自动跟着变。

(defface sorvin-dashboard-border
  '((t :inherit shadow))
  "欢迎界面的边框字符。")

(defface sorvin-dashboard-name
  '((t :inherit (bold font-lock-function-name-face)))
  "欢迎界面顶部的程序名。")

(defface sorvin-dashboard-meta
  '((t :inherit shadow))
  "次要信息：日期、问候、快捷键说明。")

(defface sorvin-dashboard-section
  '((t :inherit bold))
  "小节标题。")

(defface sorvin-dashboard-marker
  '((t :inherit font-lock-keyword-face))
  "每行开头的装饰符号与快捷键字母。")

(defface sorvin-dashboard-path
  '((t :inherit shadow))
  "条目右侧的路径。")

(defface sorvin-dashboard-time
  '((t :inherit font-lock-constant-face))
  "启动耗时。")

;;; ---------------- 取数据 ----------------

(defun sorvin/dashboard--greeting ()
  "按当前时间返回问候语。"
  (let ((hour (string-to-number (format-time-string "%H"))))
    (cond ((< hour 6)  "夜深了，注意休息")
          ((< hour 11) "早上好")
          ((< hour 13) "中午好")
          ((< hour 18) "下午好")
          (t           "晚上好"))))

(defconst sorvin/dashboard-weekdays
  ["周日" "周一" "周二" "周三" "周四" "周五" "周六"])

(defun sorvin/dashboard--date ()
  "返回形如 2026-12-06 周六 的日期串。"
  (format "%s %s"
          (format-time-string "%Y-%m-%d")
          (aref sorvin/dashboard-weekdays
                (string-to-number (format-time-string "%w")))))

(defun sorvin/dashboard--recent-files ()
  "返回可用的最近文件列表。"
  (seq-take (seq-filter (lambda (f) (and (file-exists-p f) (not (file-remote-p f))))
                        (bound-and-true-p recentf-list))
            sorvin/dashboard-max-recent))

(defun sorvin/dashboard--projects ()
  "返回已知项目根目录列表。"
  (ignore-errors (seq-take (project-known-project-roots)
                           sorvin/dashboard-max-projects)))

(defun sorvin/dashboard--org-files ()
  "返回 org 待办要扫描的文件列表，不加载 org 本体。"
  (let ((sources (bound-and-true-p org-agenda-files)))
    (unless (listp sources)
      (setq sources (list (or (bound-and-true-p org-directory) "~/org"))))
    (seq-mapcat (lambda (path)
                  (let ((path (expand-file-name path)))
                    (cond ((file-directory-p path)
                           (directory-files path t "\\.org\\'"))
                          ((file-exists-p path) (list path)))))
                sources)))

(defun sorvin/dashboard--todos ()
  "扫描 org 文件里的 TODO/NEXT 条目，最多返回 `sorvin/dashboard-max-todos' 条。"
  (let ((result nil))
    (catch 'done
      (dolist (file (sorvin/dashboard--org-files))
        (when (and (file-readable-p file)
                   (< (or (file-attribute-size (file-attributes file)) 0)
                      (* 2 1024 1024)))
          (with-temp-buffer
            (insert-file-contents file)
            (goto-char (point-min))
            (while (re-search-forward "^\\*+ \\(?:TODO\\|NEXT\\) \\(.+\\)$" nil t)
              (push (cons (match-string-no-properties 1) file) result)
              (when (>= (length result) sorvin/dashboard-max-todos)
                (throw 'done nil)))))))
    (nreverse result)))

;;; ---------------- 组装文本 ----------------

(defun sorvin/dashboard--box (lines)
  "把 LINES 包进字符框，边框用 dim 色。
LINES 里的元素可以已经带 face 属性。"
  (let* ((inner (apply #'max (mapcar #'string-width lines)))
         (edge (lambda (s) (propertize s 'face 'sorvin-dashboard-border)))
         (top (funcall edge (concat "┌" (make-string (+ inner 2) ?─) "┐")))
         (bottom (funcall edge (concat "└" (make-string (+ inner 2) ?─) "┘")))
         (body (mapcar (lambda (line)
                         (concat (funcall edge "│") " " line
                                 (make-string (- inner (string-width line)) ?\s)
                                 " " (funcall edge "│")))
                       lines)))
    (append (list top) body (list bottom))))

(defun sorvin/dashboard--blank ()
  "构造一个空行。"
  (cons "" nil))

(defun sorvin/dashboard--plain (text &optional face)
  "构造一行普通文本，可指定 FACE。"
  (cons (if face (propertize text 'face face) text) nil))

(defun sorvin/dashboard--section (title)
  "构造一个小节标题。"
  (cons (concat (propertize "▍" 'face 'sorvin-dashboard-marker)
                (propertize title 'face 'sorvin-dashboard-section))
        nil))

(defun sorvin/dashboard--empty (hint)
  "构造一行“暂无内容”的提示。"
  (sorvin/dashboard--plain (concat "   " hint) 'shadow))

(defun sorvin/dashboard--row (label note)
  "构造一行列表项：左边 LABEL，右边 NOTE。
左侧统一 5 格缩进，保证各条目的路径列对齐。"
  (concat "   "
          (propertize "›" 'face 'sorvin-dashboard-marker)
          " "
          label
          (make-string (max 1 (- 34 (string-width label))) ?\s)
          (propertize note 'face 'sorvin-dashboard-path)))

(defun sorvin/dashboard--file-line (file)
  "把 FILE 渲染成一条列表项。"
  (let ((name (truncate-string-to-width (file-name-nondirectory file) 30 nil nil "…"))
        (dir (abbreviate-file-name (file-name-directory file))))
    (cons (sorvin/dashboard--row name dir)
          (lambda (_) (find-file file)))))

(defun sorvin/dashboard--project-line (root)
  "把项目根目录 ROOT 渲染成一条列表项。"
  (let* ((name (file-name-nondirectory (directory-file-name root)))
         (label (truncate-string-to-width name 30 nil nil "…"))
         (path (abbreviate-file-name root)))
    (cons (sorvin/dashboard--row label path)
          (lambda (_) (dired root)))))

(defun sorvin/dashboard--todo-line (entry)
  "把待办 ENTRY（标题 . 文件）渲染成一条列表项。"
  (let ((heading (truncate-string-to-width (car entry) 40 nil nil "…"))
        (file (abbreviate-file-name (cdr entry))))
    (cons (concat "   "
                  (propertize "•" 'face 'sorvin-dashboard-marker)
                  " "
                  (propertize heading 'face 'bold)
                  "  "
                  (propertize file 'face 'sorvin-dashboard-path))
          (lambda (_) (find-file (cdr entry))))))

(defun sorvin/dashboard--hint ()
  "构造底部快捷键说明，字母用强调色。"
  (concat "   "
          (mapconcat (lambda (pair)
                       (concat (propertize (car pair) 'face 'sorvin-dashboard-marker)
                               " "
                               (propertize (cdr pair) 'face 'sorvin-dashboard-meta)))
                     '(("f" . "找文件") ("r" . "最近") ("p" . "项目")
                       ("a" . "日程") ("t" . "终端") ("g" . "刷新") ("q" . "关闭"))
                     "   ")))

(defun sorvin/dashboard--banner ()
  "构造顶部的字符框，内容保持纯 ASCII，避免中文字宽影响对齐。"
  (let* ((name-line (concat (propertize "s o r v i n" 'face 'sorvin-dashboard-name)
                            (propertize "  ·  " 'face 'sorvin-dashboard-border)
                            (propertize "e m a c s" 'face 'sorvin-dashboard-name)))
         (meta-line (concat (propertize (format "Emacs %s"
                                                (car (split-string emacs-version " ")))
                                       'face 'sorvin-dashboard-meta)
                            (propertize "   ·   " 'face 'sorvin-dashboard-border)
                            (propertize (format "%.2fs" (string-to-number (emacs-init-time)))
                                        'face 'sorvin-dashboard-time))))
    (sorvin/dashboard--box (list name-line meta-line))))

(defun sorvin/dashboard--lines ()
  "构造整个界面的行列表，每行为 (TEXT . ACTION)。"
  (let* ((recent (sorvin/dashboard--recent-files))
         (projects (sorvin/dashboard--projects))
         (todos (sorvin/dashboard--todos))
         (lines (mapcar (lambda (s) (sorvin/dashboard--plain s))
                        (sorvin/dashboard--banner))))
    (setq lines (append lines
                        (list (sorvin/dashboard--blank)
                              (sorvin/dashboard--plain
                               (format "%s   %s"
                                       (sorvin/dashboard--date)
                                       (sorvin/dashboard--greeting))
                               'sorvin-dashboard-meta)
                              (sorvin/dashboard--blank))))

    (setq lines (append lines (list (sorvin/dashboard--section "最近文件"))))
    (setq lines (append lines
                        (if recent
                            (mapcar #'sorvin/dashboard--file-line recent)
                          (list (sorvin/dashboard--empty "还没有打开过文件")))))

    (setq lines (append lines (list (sorvin/dashboard--blank)
                                    (sorvin/dashboard--section "项目"))))
    (setq lines (append lines
                        (if projects
                            (mapcar #'sorvin/dashboard--project-line projects)
                          (list (sorvin/dashboard--empty "还没有记录的项目")))))

    (setq lines (append lines (list (sorvin/dashboard--blank)
                                    (sorvin/dashboard--section "待办"))))
    (setq lines (append lines
                        (if todos
                            (mapcar #'sorvin/dashboard--todo-line todos)
                          (list (sorvin/dashboard--empty "org 里没有 TODO 条目")))))

    (setq lines (append lines
                        (list (sorvin/dashboard--blank)
                              (sorvin/dashboard--plain (sorvin/dashboard--hint)))))
    lines))

;;; ---------------- 渲染 ----------------

(defun sorvin/dashboard--clickable (text action)
  "给 TEXT 加上鼠标点击和回车触发 ACTION 的属性。
自己实现而不用 button.el，是为了让文字保留本来的配色。"
  (let ((map (make-sparse-keymap))
        (fn action))
    (define-key map [mouse-1] (lambda () (interactive) (funcall fn)))
    (define-key map (kbd "RET") (lambda () (interactive) (funcall fn)))
    (add-text-properties 0 (length text)
                         (list 'keymap map
                               'mouse-face 'highlight
                               'help-echo "点击或回车打开")
                         text)
    text))

(defvar-local sorvin/dashboard--rendered-width nil
  "上次渲染时用的窗口宽度。窗口宽度变了要重排，否则字会偏在左边。")

(defun sorvin/dashboard--render ()
  "按当前窗口宽度居中渲染界面。"
  (let* ((inhibit-read-only t)
         ;; 首帧时这个 buffer 可能还没进窗口，用它的窗口；拿不到就退回 selected
         (win (get-buffer-window (current-buffer)))
         (avail (if win (window-body-width win) (window-body-width)))
         (lines (sorvin/dashboard--lines))
         (width (apply #'max 1 (mapcar (lambda (l) (string-width (car l))) lines)))
         (left (max 0 (/ (- avail width) 2))))
    (setq sorvin/dashboard--rendered-width avail)
    (erase-buffer)
    (dolist (line lines)
      (insert (make-string left ?\s))
      (if (cdr line)
          (insert (sorvin/dashboard--clickable (car line) (cdr line)))
        (insert (car line)))
      (insert "\n"))
    (goto-char (point-min))))

(defvar sorvin/dashboard-mode-map
  (let ((map (make-sparse-keymap)))
    (set-keymap-parent map special-mode-map)
    (define-key map (kbd "q") #'quit-window)
    (define-key map (kbd "g") #'sorvin/dashboard-refresh)
    (define-key map (kbd "f") #'consult-find)
    (define-key map (kbd "r") #'consult-recent-file)
    (define-key map (kbd "p") #'project-switch-project)
    (define-key map (kbd "a") #'org-agenda)
    (define-key map (kbd "t") #'sorvin/vterm-here)
    (define-key map (kbd "P") #'sorvin/run-pi)
    (define-key map (kbd "?") #'describe-mode)
    map)
  "欢迎界面的按键表。")

(define-derived-mode sorvin/dashboard-mode special-mode "欢迎"
  "sorvin-emacs 的启动欢迎界面。"
  (setq-local truncate-lines t
              cursor-type nil
              mode-line-format nil
              word-wrap nil)
  (hl-line-mode -1))

(defun sorvin/dashboard-refresh ()
  "重新渲染欢迎界面。"
  (interactive)
  (when (derived-mode-p 'sorvin/dashboard-mode)
    (sorvin/dashboard--render)))

(defun sorvin/dashboard ()
  "打开欢迎界面；作为 `initial-buffer-choice' 时只返回 buffer。"
  (interactive)
  (let ((buffer (get-buffer-create sorvin/dashboard-buffer-name)))
    (with-current-buffer buffer
      (unless (derived-mode-p 'sorvin/dashboard-mode)
        (sorvin/dashboard-mode))
      (sorvin/dashboard--render))
    (if (called-interactively-p 'interactive)
        (switch-to-buffer buffer)
      buffer)))

;; 只有启动时没有指定文件才出现
(setq initial-buffer-choice #'sorvin/dashboard)

;; 启动时首帧是 Emacs 默认的 80 列，字体和窗口尺寸都还没定下来，
;; 这时候居中是按 80 列算的，picture 就贴在左边。所以：窗口一变形就重排。
(defun sorvin/dashboard--resize-rerender (&rest _)
  "窗口宽度和上次渲染时不一样就重新居中。"
  (let ((buf (get-buffer sorvin/dashboard-buffer-name)))
    (when (buffer-live-p buf)
      (let ((win (get-buffer-window buf)))
        (when (and win
                   (not (eq (window-body-width win)
                            (buffer-local-value 'sorvin/dashboard--rendered-width buf))))
          (with-current-buffer buf
            (sorvin/dashboard--render)))))))

(add-hook 'window-size-change-functions #'sorvin/dashboard--resize-rerender)

;; 首帧定下来之后再补一次，防止 frame 尺寸在 window-setup-hook 之前就设好、不再触发变化
(add-hook 'window-setup-hook
          (lambda ()
            (run-with-idle-timer 0.1 nil #'sorvin/dashboard--resize-rerender)))

;; 随时唤回欢迎界面
(global-set-key (kbd "C-c d") #'sorvin/dashboard)

(provide 'init-dashboard)
;;; init-dashboard.el ends here