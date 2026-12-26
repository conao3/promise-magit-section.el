;;; promise-magit-section-tests.el --- Test definitions for promise-magit-section  -*- lexical-binding: t; -*-

;; Copyright (C) 2019  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; URL: https://github.com/conao3/promise-magit-section.el

;; This program is free software: you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <http://www.gnu.org/licenses/>.

;;; Commentary:

;; Test definitions for `promise-magit-section'.


;;; Code:

(require 'cort)
(require 'promise-magit-section)

(defun promise-magit-section-test--wait (promise)
  (promise-wait-value (promise-wait 2 (promise-catch promise #'identity))))

(defun promise-magit-section-test--render (promise &optional hide options)
  (let ((inhibit-read-only t)
        section)
    (erase-buffer)
    (remove-overlays)
    (magit-insert-section (magit-section)
      (setq section
            (promise-magit-section-insert "Async" promise nil hide options))
      (magit-insert-section (magit-section 'next)
        (magit-insert-heading "Next")
        (insert "Unchanged\n")))
    (magit-section-show magit-root-section)
    section))

(defun promise-magit-section-test--resolve ()
  (with-temp-buffer
    (magit-section-mode)
    (let* (resolve
           (promise (promise-new (lambda (ok _) (setq resolve ok))))
           (section (promise-magit-section-test--render promise)))
      (goto-char (oref section start))
      (let ((pending (buffer-string)))
        (funcall resolve "First\nSecond\n")
        (promise-magit-section-test--wait promise)
        (list pending (buffer-string)
              (eq section (magit-section-at (oref section content)))
              (eq section (magit-current-section)))))))

(defun promise-magit-section-test--fold (hide)
  (with-temp-buffer
    (magit-section-mode)
    (let* (resolve
           (promise (promise-new (lambda (ok _) (setq resolve ok))))
           (section (promise-magit-section-test--render promise hide)))
      (goto-char (oref section start))
      (unless hide
        (call-interactively (key-binding (kbd "TAB"))))
      (funcall resolve "One\nTwo")
      (promise-magit-section-test--wait promise)
      (let ((folded (and (invisible-p (oref section content))
                         (invisible-p (+ (oref section content) 5))
                         (not (invisible-p (oref section end))))))
        (call-interactively (key-binding (kbd "TAB")))
        (list folded
              (invisible-p (oref section content))
              (buffer-string))))))

(defun promise-magit-section-test--settled (promise &optional options)
  (with-temp-buffer
    (magit-section-mode)
    (let ((section (promise-magit-section-test--render promise nil options)))
      (promise-magit-section-test--wait promise)
      (list (buffer-string) (get-text-property (oref section content) 'font-lock-face)))))

(defun promise-magit-section-test--refresh ()
  (with-temp-buffer
    (magit-section-mode)
    (let* (resolve
           (old (promise-new (lambda (ok _) (setq resolve ok))))
           (new (promise-resolve "Fresh")))
      (promise-magit-section-test--render old)
      (promise-magit-section-test--render new)
      (promise-magit-section-test--wait new)
      (funcall resolve "Stale")
      (promise-magit-section-test--wait old)
      (buffer-string))))

(defun promise-magit-section-test--kill ()
  (let* (resolve reject
         (success (promise-new (lambda (ok _) (setq resolve ok))))
         (failure (promise-new (lambda (_ fail) (setq reject fail))))
         (buffer (generate-new-buffer " *promise-section-test*")))
    (unwind-protect
        (progn
          (with-current-buffer buffer
            (magit-section-mode)
            (let ((inhibit-read-only t))
              (magit-insert-section (magit-section)
                (promise-magit-section-insert "Success" success)
                (promise-magit-section-insert "Failure" failure))))
          (kill-buffer buffer)
          (with-temp-buffer
            (insert "Untouched")
            (funcall resolve "Result")
            (funcall reject "Failure")
            (promise-magit-section-test--wait success)
            (promise-magit-section-test--wait failure)
            (list (buffer-live-p buffer) (buffer-string))))
      (when (buffer-live-p buffer)
        (kill-buffer buffer)))))

(cort-deftest promise-magit-section-test-resolve
  '((:equal (promise-magit-section-test--resolve)
            '("Async\nLoading...\nNext\nUnchanged\n"
              "Async\nFirst\nSecond\nNext\nUnchanged\n" t t))))

(cort-deftest promise-magit-section-test-fold
  '((:equal (promise-magit-section-test--fold nil)
            '(t nil "Async\nOne\nTwo\nNext\nUnchanged\n"))
    (:equal (promise-magit-section-test--fold t)
            '(t nil "Async\nOne\nTwo\nNext\nUnchanged\n"))))

(cort-deftest promise-magit-section-test-settled
  '((:equal (promise-magit-section-test--settled (promise-reject '(error "Offline")))
            '("Async\nError: Offline\nNext\nUnchanged\n" error))
    (:equal (promise-magit-section-test--settled (promise-reject "Offline"))
            '("Async\nError: Offline\nNext\nUnchanged\n" error))
    (:equal (promise-magit-section-test--settled (promise-reject '(offline . 503)))
            '("Async\nError: (offline . 503)\nNext\nUnchanged\n" error))
    (:equal (promise-magit-section-test--settled (promise-resolve 42))
            '("Async\nError: expected a string\nNext\nUnchanged\n" error))
    (:equal (promise-magit-section-test--settled (promise-resolve ""))
            '("Async\n\nNext\nUnchanged\n" nil))))

(cort-deftest promise-magit-section-test-refresh
  '((:equal (promise-magit-section-test--refresh)
            "Async\nFresh\nNext\nUnchanged\n")))

(cort-deftest promise-magit-section-test-kill
  '((:equal (promise-magit-section-test--kill)
            '(nil "Untouched"))))

(defun promise-magit-section-test--format-and-fold ()
  (with-temp-buffer
    (magit-section-mode)
    (let* ((buffer (current-buffer))
           resolve
           (promise (promise-new (lambda (ok _) (setq resolve ok))))
           (section
            (promise-magit-section-test--render
             promise t (list :loading ""
                             :format-result
                             (lambda (count)
                               (when (eq (current-buffer) buffer)
                                 (propertize (format "%d builds\n" count)
                                             'face 'bold)))))))
      (let ((pending (buffer-substring-no-properties (point-min) (point-max))))
        (with-temp-buffer
          (funcall resolve 3)
          (promise-magit-section-test--wait promise))
        (goto-char (oref section start))
        (let ((folded (and (invisible-p (oref section content))
                           (invisible-p (1- (oref section end)))
                           (not (invisible-p (oref section end))))))
          (call-interactively (key-binding (kbd "TAB")))
          (list pending (buffer-string) folded
                (invisible-p (oref section content))
                (eq 'bold (get-text-property (1- (oref section end)) 'face))
                (eq section (magit-section-at (oref section content)))
                (oref (magit-section-at (oref section end)) value)))))))

(defun promise-magit-section-test--delayed-markers ()
  (with-temp-buffer
    (magit-section-mode)
    (setq-local magit-section-inhibit-markers 'delay)
    (let ((left (promise-resolve "First\nSecond"))
          (right (promise-resolve "Third"))
          first second)
      (let ((inhibit-read-only t))
        (magit-insert-section (magit-section)
          (magit-insert-section (magit-section 'parent)
            (magit-insert-heading "Parent")
            (setq first (promise-magit-section-insert "Left" left))
            (setq second (promise-magit-section-insert "Right" right)))))
      (magit-section-show magit-root-section)
      (goto-char (oref second start))
      (narrow-to-region (point) (point-max))
      (promise-magit-section-test--wait left)
      (promise-magit-section-test--wait right)
      (let ((narrowed (and (buffer-narrowed-p)
                           (= (point-min) (oref second start))
                           (= (point) (oref second start)))))
        (widen)
        (list (buffer-string) narrowed
              (eq first (magit-section-at (oref first content)))
              (eq second (magit-section-at (oref first end)))
              (eq second (magit-section-at (oref second content)))
              (= (oref second end) (point-max)))))))

(defun promise-magit-section-test--refreshing-formatter (refresh-first)
  (with-temp-buffer
    (magit-section-mode)
    (let* (resolve called
           (old (promise-new (lambda (ok _) (setq resolve ok))))
           (new (promise-resolve "Fresh")))
      (promise-magit-section-test--render
       old nil (list :format-result
                     (lambda (result)
                       (setq called t)
                       (promise-magit-section-test--render new)
                       result)))
      (when refresh-first
        (promise-magit-section-test--render new))
      (funcall resolve "Stale")
      (promise-magit-section-test--wait old)
      (promise-magit-section-test--wait new)
      (list called (buffer-string)))))

(defun promise-magit-section-test--removed-body ()
  (with-temp-buffer
    (magit-section-mode)
    (let* ((promise (promise-resolve "Must not render"))
           (section (promise-magit-section-test--render promise))
           (inhibit-read-only t))
      (delete-region (oref section content) (oref section end))
      (promise-magit-section-test--wait promise)
      (buffer-string))))

(defun promise-magit-section-test--damaged-newline (in-formatter)
  (with-temp-buffer
    (magit-section-mode)
    (let* ((promise (promise-resolve "Must not render"))
           (inhibit-read-only t)
           section
           (damage (lambda ()
                     (delete-region (1- (oref section end)) (oref section end)))))
      (setq section
            (promise-magit-section-test--render
             promise nil
             (when in-formatter
               (list :format-result
                     (lambda (result) (funcall damage) result)))))
      (unless in-formatter
        (funcall damage))
      (promise-magit-section-test--wait promise)
      (buffer-string))))

(defun promise-magit-section-test--blank-heading ()
  (with-temp-buffer
    (magit-section-mode)
    (let ((promise (promise-resolve "Result"))
          (inhibit-read-only t)
          section)
      (magit-insert-section (magit-section)
        (setq section (promise-magit-section-insert "" promise)))
      (magit-section-show magit-root-section)
      (promise-magit-section-test--wait promise)
      (list (buffer-string)
            (= (oref section start) (point-min))
            (eq section (magit-section-at (oref section content)))))))

(cort-deftest promise-magit-section-test-options
  '((:equal (promise-magit-section-test--format-and-fold)
            '("Async\n\nNext\nUnchanged\n"
              "Async\n3 builds\nNext\nUnchanged\n" t nil t t next))
    (:equal (promise-magit-section-test--settled
             (promise-resolve 42)
             (list :format-result (lambda (_) (error "Bad input"))))
            '("Async\nError: Bad input\nNext\nUnchanged\n" error))
    (:equal (promise-magit-section-test--settled
             (promise-resolve 42) (list :format-result #'identity))
            '("Async\nError: expected a string\nNext\nUnchanged\n" error))
    (:equal (with-temp-buffer
              (condition-case err
                  (promise-magit-section-insert
                   "Invalid" (promise-resolve "") nil nil '(:loading 2))
                (wrong-type-argument (list err (buffer-string)))))
            '((wrong-type-argument stringp 2) ""))))

(cort-deftest promise-magit-section-test-body-boundaries
  '((:equal (promise-magit-section-test--delayed-markers)
            '("Parent\nLeft\nFirst\nSecond\nRight\nThird\n" t t t t t))
    (:equal (promise-magit-section-test--removed-body)
            "Async\nNext\nUnchanged\n")
    (:equal (promise-magit-section-test--damaged-newline nil)
            "Async\nLoading...Next\nUnchanged\n")
    (:equal (promise-magit-section-test--damaged-newline t)
            "Async\nLoading...Next\nUnchanged\n")
    (:equal (promise-magit-section-test--blank-heading)
            '("\nResult\n" t t))))

(cort-deftest promise-magit-section-test-stale-formatter
  '((:equal (promise-magit-section-test--refreshing-formatter t)
            '(nil "Async\nFresh\nNext\nUnchanged\n"))
    (:equal (promise-magit-section-test--refreshing-formatter nil)
            '(t "Async\nFresh\nNext\nUnchanged\n"))))

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; promise-magit-section-tests.el ends here
