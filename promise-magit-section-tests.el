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

(defun promise-magit-section-test--render (promise &optional hide)
  (let ((inhibit-read-only t)
        section)
    (erase-buffer)
    (remove-overlays)
    (magit-insert-section (magit-section)
      (setq section (promise-magit-section-insert "Async" promise nil hide))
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

(defun promise-magit-section-test--settled (promise)
  (with-temp-buffer
    (magit-section-mode)
    (let ((section (promise-magit-section-test--render promise)))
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

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; promise-magit-section-tests.el ends here
