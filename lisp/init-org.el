;;; init-org.el --- org-mode：日记 / 笔记 -*- lexical-binding: t; -*-

;; 只留日记与笔记。GTD（状态机、收件箱、议程视图、refile、归档）和时钟
;; 都拿掉了：org 回到自带的关键字（TODO / DONE）与默认行为。
;;
;; 目录布局（沿用现有结构）
;; ============
;; ~/org-notes/                 org 总目录
;;   agenda/                    零散 org：notes.org work.org …
;;   roam/                      笔记（books / articles / reference / main / daily）
;;   book/ life/ plan/ work/ …  旧目录，需要时手动打开
;; ~/Documents/journal/         月度日记：2023-09.org …
;;
;; 日记文件是「平铺日期标题」格式，不是 org 的 datetree：
;;   * 2026-09-01 Tuesday
;;   :PROPERTIES:
;;   :CREATED:  20260901
;;   :END:
;;   ** 早上…
;; 所以日记捕获不能用 file+datetree，走 (function …) 自己定位/创建当天标题。

;;; Code:

(defconst sorvin/org-dir (expand-file-name "~/org-notes/")
  "org 总目录。")

(defconst sorvin/org-agenda-dir (expand-file-name "agenda" sorvin/org-dir)
  "零散 org 所在目录（只收这一层的 .org）。")

(defconst sorvin/org-note-dir (expand-file-name "roam" sorvin/org-dir)
  "笔记目录。没接 org-roam，就是普通 org 文件，靠 ripgrep/consult 搜。")

(defconst sorvin/org-notes-file (expand-file-name "notes.org" sorvin/org-agenda-dir)
  "随手记的落点。")

(defconst sorvin/org-journal-dir (expand-file-name "~/Documents/journal/")
  "月度日记目录。")

(dolist (dir (list sorvin/org-dir sorvin/org-agenda-dir sorvin/org-note-dir
                   sorvin/org-journal-dir))
  (unless (file-directory-p dir)
    (make-directory dir t)))

;;; 日记：定位/创建当天的日期标题
(defun sorvin/org-journal-month-file ()
  "当月的日记文件，如 ~/Documents/journal/2026-12.org。"
  (expand-file-name (format-time-string "%Y-%m.org") sorvin/org-journal-dir))

(defun sorvin/org-journal--ensure-headers (buffer)
  "给新建的月度文件补上和历史文件一致的头部。"
  (with-current-buffer buffer
    (when (= (point-max) (point-min))
      (insert (format "#+TITLE: %s 年 %s 月日记\n"
                      (format-time-string "%Y") (format-time-string "%m"))
              "#+STARTUP: overview\n"
              "#+CATEGORY: Journal\n"
              "#+OPTIONS: ^:nil toc:t\n\n"))))

(defun sorvin/org-journal-capture-place ()
  "打开当月日记，定位到今天的日期标题（没有就建），返回该标题的位置。
给 org-capture 的 (function …) 目标用。

org-capture 的 entry 类型只有在 :target-entry-p 为真时，
才会把模板按「当前标题的子条目」插入（level = 标题层级 + 1，
并跳到子树末尾）。function 类型的 target 默认不带这个标记，
所以得在这里自己置上，否则条目会被当成同级标题（* 而不是 **）。
"
  (let* ((file (sorvin/org-journal-month-file))
         (date (format-time-string "%Y-%m-%d %A"))
         (re (format "^\\* %s\\s-*$" (regexp-quote date))))
    (set-buffer (find-file-noselect file))
    (sorvin/org-journal--ensure-headers (current-buffer))
    (goto-char (point-min))
    (unless (re-search-forward re nil t)
      ;; 新的一天：追加到文件末尾，格式与历史一致
      (goto-char (point-max))
      (unless (bolp) (insert "\n"))
      (insert (format "* %s\n:PROPERTIES:\n:CREATED:  %s\n:END:\n"
                      date (format-time-string "%Y%m%d")))
      ;; 刚插入完再搜一次，保证两条路径最后都停在标题行上
      (goto-char (point-min))
      (re-search-forward re nil t))
    (org-beginning-of-line)
    (org-capture-put :target-entry-p t)
    (point)))

(defun sorvin/org-open-journal ()
  "打开今天的日记（当月文件 + 当天标题）。"
  (interactive)
  (let ((pos (sorvin/org-journal-capture-place)))
    (switch-to-buffer (current-buffer))
    (goto-char pos)
    (org-show-entry)))

;;; 议程文件清单
;; 仍给 org-agenda 用（C-c a 看日程、按标签扫），但不再有定制视图。
(defconst sorvin/org-agenda-skip '("all-posts.org" "readme.org")
  "不算议程文件的文件（博客导出产物、目录说明）。")

(defun sorvin/org-agenda-file-list ()
  "agenda 目录下参与议程的 .org。
排除 `sorvin/org-agenda-skip' 里的文件，以及 *_archive.org。
新加文件后 M-x sorvin/org-refresh-agenda-files 或重启生效。"
  (seq-filter
   (lambda (f)
     (and (not (member (file-name-nondirectory f) sorvin/org-agenda-skip))
          (not (string-match-p "_archive\\.org\\'" f))))
   (directory-files sorvin/org-agenda-dir t "\\.org\\'")))

(defun sorvin/org-refresh-agenda-files ()
  "重新扫一遍议程目录。"
  (interactive)
  (setq org-agenda-files (sorvin/org-agenda-file-list))
  (message "议程文件 %d 个" (length org-agenda-files)))

;;; org 本体
(use-package org
  :ensure nil
  :mode ("\\.org\\'" . org-mode)
  :bind (("C-c a" . org-agenda)
         ("C-c c" . org-capture)
         ("C-c l" . org-store-link))
  :init
  (setq org-directory sorvin/org-dir
        org-default-notes-file sorvin/org-notes-file
        org-agenda-files (sorvin/org-agenda-file-list)

        ;; 显示与编辑
        org-startup-indented t
        ;; nil = 全部展开。'content 会把正文折起来，用 evil 的 j/k 往下走时
        ;; 光标落进看不见的折叠文本里，表现出来就是「光标没了」，
        ;; 必须按 TAB 展开才重新可见。想折叠用时按 TAB / za 手动折即可。
        org-startup-folded nil
        org-hide-emphasis-markers t
        org-return-follows-link t
        org-adapt-indentation nil
        org-ellipsis " ▾"
        org-image-actual-width nil
        org-src-fontify-natively t
        org-src-tab-acts-natively t
        org-src-preserve-indentation t
        org-confirm-babel-evaluate nil
        org-catch-invisible-edits 'show
        org-support-shift-select t
        org-deadline-warning-days 7
        org-time-stamp-rounding-minutes '(1 1)

        ;; 捕获：只留 n 笔记 / j 日记
        org-capture-templates
        `(("n" "笔记" entry (file+headline ,sorvin/org-notes-file "Quick notes")
           "* %? :note:\n  %U\n  %i\n")
          ("j" "日记" entry (function sorvin/org-journal-capture-place)
           "** %U %?\n")))

  :config
  (org-babel-do-load-languages
   'org-babel-load-languages
   '((emacs-lisp . t)
     (python . t)
     (sql . t)
     (shell . t)
     (js . t)))

  ;; 议程：只剩一个按标签扫笔记的视图
  (setq org-agenda-compact-blocks t
        org-agenda-sticky t
        org-agenda-start-on-weekday nil
        org-agenda-span 'day
        org-agenda-include-diary nil
        org-agenda-window-setup 'current-window
        org-agenda-custom-commands
        '(("N" "笔记" tags "NOTE"
           ((org-agenda-overriding-header "笔记")
            (org-tags-match-list-sublevels t)))))

  (add-hook 'org-agenda-mode-hook #'hl-line-mode)
  ;; agenda 的标签列随窗口宽度重排
  (add-hook 'org-agenda-mode-hook
            (lambda () (add-hook 'window-configuration-change-hook
                                 #'org-agenda-align-tags nil t)))

  (define-key org-mode-map (kbd "C-M-<up>") #'org-up-element))

;;; 视觉增强：标题、表格、列表、代码块一次性变干净
(use-package org-modern
  :ensure t
  :hook ((org-mode . org-modern-mode)
         (org-agenda-finalize . org-modern-agenda))
  :init
  (setq org-modern-star 'replace
        org-modern-table-vertical 1
        org-modern-table-horizontal 0.2
        org-modern-list '((43 . "•") (45 . "–") (42 . "◦"))
        org-modern-todo t
        org-modern-tag t
        org-modern-block-fringe nil))

;;; 折叠快捷键：evil 的 normal 状态把 TAB 绑成了 evil-jump-forward，
;;; 不处理的话在 org 里按 TAB 是"跳到上一个跳转点"，不会折叠标题。
;;; 这里用 buffer-local 的 state 键位（优先级高于全局 state map）把 TAB 还给 org。
(defun sorvin/org-evil-keys ()
  "在 org buffer 里恢复 TAB 的折叠语义。"
  (when (bound-and-true-p evil-mode)
    (evil-local-set-key 'normal (kbd "TAB") #'org-cycle)
    (evil-local-set-key 'normal (kbd "<tab>") #'org-cycle)
    (evil-local-set-key 'normal (kbd "S-TAB") #'org-shifttab)
    ;; vim 的 za：切换当前子树的折叠状态
    (evil-local-set-key 'normal (kbd "z a") #'org-cycle)))

(add-hook 'org-mode-hook #'sorvin/org-evil-keys)

(provide 'init-org)
;;; init-org.el ends here
