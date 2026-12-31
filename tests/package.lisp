(defpackage #:app-package-backend-macos/tests
  (:use #:cl #:rove #:app-package-protocol #:app-package-backend-macos)
  (:import-from #:rove-fixtures #:deffixture #:with-fixture #:yield))

(in-package #:app-package-backend-macos/tests)

(defvar *directory-counter* 0)

(deffixture temp-dir ()
  (let ((dir (merge-pathnames
              (format nil "app-package-macos-test-~36R-~D/"
                      (random (expt 36 8)) (incf *directory-counter*))
              (uiop:temporary-directory))))
    (ensure-directories-exist dir)
    (yield dir)
    (uiop:delete-directory-tree dir :validate t :if-does-not-exist :ignore)))

(defun ascii (string)
  (map '(vector (unsigned-byte 8)) #'char-code string))

(defun text (octets)
  (map 'string #'code-char octets))

(defun write-file (directory relative content)
  (let ((path (merge-pathnames relative directory)))
    (ensure-directories-exist path)
    (with-open-file (out path :direction :output :if-exists :supersede
                              :element-type '(unsigned-byte 8))
      (write-sequence (if (stringp content) (ascii content) content) out))
    path))

(defun file-octets (path)
  (with-open-file (in path :element-type '(unsigned-byte 8))
    (let ((data (make-array (file-length in) :element-type '(unsigned-byte 8))))
      (read-sequence data in)
      data)))

(defun png (side)
  (image-protocol:encode-image
   (image-protocol:make-image
    :width side :height side :format :rgba
    :pixels (make-array (* 4 side side) :element-type '(unsigned-byte 8)
                                        :initial-element 128))
   :png))

(defun lines (string)
  "STRING's lines. The text must end with a newline: the last element is \"\"."
  (uiop:split-string string :separator '(#\Newline)))

;;; Property lists, read back as Lisp data: a dict is (:dict (key . value) ...)
;;; in file order, an array (:array value ...), a string a string, an integer
;;; an integer, <true/> T and <false/> NIL.

(defun element-children (element)
  (remove-if-not #'xml-protocol:xml-element-p
                 (xml-protocol:xml-element-children element)))

(defun plist-node-value (element)
  (let ((name (xml-protocol:xml-element-local-name element))
        (children (element-children element)))
    (cond ((equal name "dict")
           (cons :dict
                 (loop for (key value) on children by #'cddr
                       collect (cons (xml-protocol:xml-element-text key)
                                     (plist-node-value value)))))
          ((equal name "array") (cons :array (mapcar #'plist-node-value children)))
          ((equal name "string") (xml-protocol:xml-element-text element))
          ((equal name "integer")
           (parse-integer (xml-protocol:xml-element-text element)))
          ((equal name "true") t)
          ((equal name "false") nil)
          (t (error "Not a property list element: ~A" name)))))

(defun plist-value (text)
  "The value of the property list TEXT.  The DOCTYPE line is left out before
parsing: the parser does not fetch Apple's DTD."
  (let* ((without-doctype
           (format nil "~{~A~%~}"
                   (remove-if (lambda (line) (eql 0 (search "<!DOCTYPE" line)))
                              (lines text))))
         (root (xml-protocol:document-root-element
                (xml-protocol:decode without-doctype))))
    (plist-node-value (first (element-children root)))))

(defun make-dist (directory)
  (write-file directory "dist/hello" "#!/bin/sh")
  (write-file directory "dist/lib/libfoo.dylib" "MACH")
  (write-file directory "www/index.html" "<h1>hello</h1>")
  directory)

(defun simple-application (directory &rest overrides)
  "One GUI entry point, with what an .app requires."
  (make-dist directory)
  (apply #'make-application
         (append overrides
                 (list :name "hello" :version "1.2.3" :display-name "Hello"
                       :identifier "org.example.hello"
                       :payloads (list (make-payload
                                        :source (merge-pathnames "dist/" directory)
                                        :role :program))
                       :entry-points (list (make-entry-point
                                            :name "hello" :executable "hello"
                                            :kind :gui))))))

(defun agent-service ()
  (make-service :name "hello-agent" :description "Hello agent"
                :entry-point "hello" :arguments '("--agent") :scope :user
                :restart :on-failure :restart-delay 5
                :environment '(("HELLO_MODE" . "agent"))
                :working-directory :data))

(defun daemon-service ()
  (make-service :name "hello-daemon" :entry-point "hello" :scope :system
                :user "hello" :after '(:network) :log '(:file "daemon.log")))

(defun full-application (directory)
  "A GUI application with a command, icons, a desktop entry, an agent, and
things an .app cannot express: a daemon, requirements, hooks."
  (simple-application
   directory
   :summary "Says hello" :vendor "Example Org"
   :payloads (list (make-payload :source (merge-pathnames "dist/" directory)
                                 :role :program)
                   (make-payload :source (merge-pathnames "www/" directory)
                                 :role :resource :destination "www/"))
   :entry-points (list (make-entry-point :name "hello" :executable "hello"
                                         :kind :gui)
                       (make-entry-point :name "helloctl" :executable "hello"
                                         :arguments '("--ctl") :on-path t))
   :icons (make-icon-set :sources (list (png 64)))
   :desktop-entry (make-desktop-entry :categories '("Utility")
                                      :mime-types '("text/x-hello")
                                      :url-schemes '("hello")
                                      :autostart t)
   :services (list (agent-service) (daemon-service))
   :requirements (list (make-requirement :format :deb :name "libc6"))
   :hooks (list (make-hook :phase :post-install :shell :sh
                           :script "echo configured"))))

(defun arm64 (&rest options)
  (apply #'make-macos-app-backend :architecture "arm64" options))

(defmacro quietly (&body body)
  "BODY with the unsupported-feature warnings muffled."
  `(handler-bind ((unsupported-feature #'muffle-warning))
     ,@body))
