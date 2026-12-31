(in-package #:app-package-backend-macos)

(defun greet (name)
  "A greeting for NAME."
  (check-type name string)
  (format nil "Hello, ~a!" name))
