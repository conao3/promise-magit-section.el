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

(require 'cl-lib)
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

(defun promise-magit-section-insert (heading promise &optional value hide options)
  "Insert a section with HEADING and a body supplied by PROMISE.
Call this inside an enclosing `magit-insert-section'.  Return the
new section.  Identify it across refreshes by VALUE, or by HEADING
if VALUE is nil.  If HIDE is non-nil, fold the section initially.

OPTIONS is a plist accepting :loading, a string displayed while
PROMISE is pending (default \"Loading...\"), and :format-result, a
function called with the resolved value in the section buffer.
The resolved value, or the result of the formatter when given,
must be a string.  A rejection or formatter error is displayed
in the section.  Settlement preserves visibility, and replaced
sections and killed buffers are ignored."
  (cl-destructuring-bind (&key (loading "Loading...") format-result) options
    (unless (stringp loading)
      (signal 'wrong-type-argument (list 'stringp loading)))
    (unless (or (null format-result) (functionp format-result))
      (signal 'wrong-type-argument (list 'functionp format-result)))
    (let* ((root magit-root-section)
           (section
            (magit-insert-section async
                (promise-magit-section (or value heading) hide)
              (magit-insert-heading
               (if (or (null heading) (equal heading "")) "\n" heading))
              ;; Magit can delay creating start and end markers until
              ;; the root is finished.  Keep the body boundary live too.
              (when (integerp (oref async content))
                (oset async content (copy-marker (oref async content))))
              (insert (promise-magit-section--body loading)))))
      (promise-then
       promise
       (lambda (result)
         (promise-magit-section--settle root section result format-result nil))
       (lambda (reason)
         (promise-magit-section--settle root section reason nil t)))
      section)))

(defun promise-magit-section--body (text)
  "Return TEXT with a final newline, adding one if needed."
  (if (string-suffix-p "\n" text)
      text
    (concat text "\n")))

(defun promise-magit-section--error-text (reason)
  "Render REASON as a section error."
  (let ((print-circle t))
    (propertize
     (format "Error: %s"
             (if (and (symbolp (car-safe reason))
                      (get (car-safe reason) 'error-conditions)
                      (proper-list-p reason))
                 (error-message-string reason)
               reason))
     'font-lock-face 'error)))

(defun promise-magit-section--result-text (result formatter)
  "Return body text for RESULT, optionally applying FORMATTER."
  (condition-case reason
      (let ((text (if formatter
                      (save-current-buffer
                        (save-restriction
                          (funcall formatter result)))
                    result)))
        (if (stringp text)
            text
          (propertize "Error: expected a string" 'font-lock-face 'error)))
    (error (promise-magit-section--error-text reason))))

(defun promise-magit-section--live-p (root section)
  "Return non-nil if SECTION still has a body under ROOT in this buffer."
  (let ((start (oref section start))
        (content (oref section content))
        (end (oref section end)))
    (and (derived-mode-p 'magit-section-mode)
         (eq root magit-root-section)
         (markerp start)
         (eq (marker-buffer start) (current-buffer))
         (markerp content)
         (eq (marker-buffer content) (current-buffer))
         (markerp end)
         (eq (marker-buffer end) (current-buffer))
         (< start content end)
         (eq (char-before end) ?\n)
         (eq (get-text-property start 'magit-section) section)
         (eq (get-text-property content 'magit-section) section)
         (eq (get-text-property (1- end) 'magit-section) section))))

(defun promise-magit-section--settle (root section value formatter rejected)
  "Render VALUE in SECTION under ROOT, using FORMATTER unless REJECTED."
  (let ((start (oref section start)))
    (when-let* ((buffer (and (markerp start) (marker-buffer start))))
      (with-current-buffer buffer
        (save-excursion
          (save-restriction
            (widen)
            (when (promise-magit-section--live-p root section)
              (let ((text (if rejected
                              (promise-magit-section--error-text value)
                            (promise-magit-section--result-text value formatter))))
                ;; A formatter can refresh or even kill the buffer.
                (when (promise-magit-section--live-p root section)
                  (promise-magit-section--replace-body section text))))))))))

(defun promise-magit-section--replace-body (section text)
  "Replace the live SECTION body with TEXT."
  (let* ((content (oref section content))
         (start (marker-position content))
         (last (1- (oref section end)))
         (keymap (get-text-property last 'keymap))
         (newline (and (string-suffix-p "\n" text) (1- (length text))))
         (inhibit-read-only t))
    ;; Keep the final newline in place so the fold overlay never
    ;; evaporates and neighboring section boundaries remain intact.
    (delete-region start last)
    (goto-char start)
    ;; Avoid copying a large TEXT that has no final newline to drop.
    (insert (if newline (substring text 0 newline) text))
    (set-marker content start)
    (set-text-properties (point) (1+ (point))
                         (and newline (text-properties-at newline text)))
    (put-text-property start (1+ (point)) 'magit-section section)
    (when keymap
      (put-text-property start (1+ (point)) 'keymap keymap))))

(provide 'promise-magit-section)

;; Local Variables:
;; indent-tabs-mode: nil
;; End:

;;; promise-magit-section.el ends here
