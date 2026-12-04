;;; promise-magit-section.el --- Asynchronous Magit sections  -*- lexical-binding: t; -*-

;; Copyright (C) 2020  Naoya Yamashita

;; Author: Naoya Yamashita <conao3@gmail.com>
;; Version: 0.0.1
;; Keywords: convenience
;; Package-Requires: ((emacs "28.1") (magit-section "4.7.1") (promise "20210307.727"))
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

;; Use `promise-magit-section-insert' inside a root `magit-insert-section'
;; in a buffer derived from `magit-section-mode'.  The promise supplies
;; the body text.  Use the usual Magit section commands to fold it.


;;; Code:

(require 'magit-section)
(require 'promise)
(require 'subr-x)

(defgroup promise-magit-section nil
  "Asynchronous Magit sections."
  :prefix "promise-magit-section-"
  :group 'tools
  :link '(url-link :tag "Github" "https://github.com/conao3/promise-magit-section.el"))

(defclass promise-magit-section (magit-section) ()
  "Section whose body is supplied by a promise.")

(defun promise-magit-section-insert (heading promise &optional value hide)
  "Insert a section with HEADING and a body supplied by PROMISE.
Call this inside an enclosing `magit-insert-section'.  Return the
new section.  PROMISE must resolve to a string.  Show a loading
message while it is pending, and show an error if it is rejected.
Identify the section when refreshing by VALUE, or by HEADING
if VALUE is nil.  If HIDE is non-nil, fold the section initially.
Settling PROMISE preserves the section's visibility.  Results
for replaced sections or killed buffers are discarded."
  (let* ((root magit-root-section)
         (section
          (magit-insert-section (promise-magit-section (or value heading) hide)
            (magit-insert-heading heading)
            (insert "Loading...\n"))))
    (promise-then
     promise
     (lambda (result)
       (promise-magit-section--update
        root section
        (if (stringp result)
            result
          (propertize "Error: expected a string" 'font-lock-face 'error))))
     (lambda (reason)
       (promise-magit-section--update
        root section
        (propertize (format "Error: %s"
                            (if (and (consp reason) (symbolp (car reason)))
                                (error-message-string reason)
                              reason))
                    'font-lock-face 'error))))
    section))

(defun promise-magit-section--update (root section text)
  "Replace SECTION's loading message with TEXT if ROOT is still current."
  (let ((start (oref section start)))
    (when (and (markerp start) (marker-buffer start))
      (with-current-buffer (marker-buffer start)
        (save-restriction
          (widen)
          (when (and (derived-mode-p 'magit-section-mode)
                     (eq root magit-root-section)
                     (eq (get-text-property start 'magit-section) section))
            (let ((content (oref section content))
                  (end (oref section end))
                  (inhibit-read-only t))
              ;; Edit inside the existing body so fold overlays and
              ;; adjacent section markers keep their boundaries.
              (save-excursion
                (goto-char (1+ content))
                (delete-region (point) (1- end))
                (insert-and-inherit (string-remove-suffix "\n" text))
                (put-text-property (1+ content) (point) 'magit-section section)
                (delete-region content (1+ content))))))))))

(provide 'promise-magit-section)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; promise-magit-section.el ends here
