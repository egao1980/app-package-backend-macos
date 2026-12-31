(in-package #:app-package-backend-macos)

;;; Property lists. A value is a string, an integer, :TRUE, :FALSE,
;;; (:ARRAY item...) or (:DICT (key . value)...). A key whose value is NIL has
;;; nothing to say and is left out.

(defun plist-node (value)
  "The XML element of the property list VALUE."
  (flet ((element (name &rest children)
           (apply #'xml-protocol:make-xml-element name '() children)))
    (etypecase value
      (string (element "string" value))
      (integer (element "integer" (format nil "~D" value)))
      ((eql :true) (element "true"))
      ((eql :false) (element "false"))
      ((cons (eql :array))
       (apply #'element "array" (mapcar #'plist-node (rest value))))
      ((cons (eql :dict))
       (apply #'element "dict"
              (loop for (key . item) in (rest value)
                    when item
                      collect (element "key" key)
                      and collect (plist-node item)))))))

(defun plist-text (value)
  "The property list file that holds VALUE."
  ;; :PRETTY also puts the head on lines of its own and ends the last line
  (xml-protocol:encode
   (xml-protocol:make-xml-document
    :children (list (xml-protocol:make-xml-doctype
                     "plist"
                     :public-id "-//Apple//DTD PLIST 1.0//EN"
                     :system-id "http://www.apple.com/DTDs/PropertyList-1.0.dtd")
                    (xml-protocol:make-xml-element
                     "plist" '(("version" . "1.0")) (plist-node value))))
   :pretty t))

(defun invalid (application backend problem)
  "Signal the protocol's error for a description that lacks what a file needs."
  (error 'invalid-application :application application :backend backend
                              :problems (list problem)))

;;; Info.plist

(defun url-types (application)
  "The value of CFBundleURLTypes, or NIL without URL schemes."
  (let* ((entry (application-desktop-entry application))
         (schemes (and entry (desktop-entry-url-schemes entry))))
    (when schemes
      `(:array (:dict ("CFBundleURLName" . ,(application-identifier application))
                      ("CFBundleURLSchemes" :array ,@schemes))))))

(defun info-plist (application backend)
  "The text of the bundle's Contents/Info.plist."
  (let ((name (application-display-name application))
        (version (application-version application))
        (entry-point (or (application-primary-entry-point application)
                         (invalid application backend
                                  (problem :missing-entry-point application
                                           "there is no entry point to open")))))
    (plist-text
     `(:dict
       ("CFBundleName" . ,name)
       ("CFBundleDisplayName" . ,name)
       ("CFBundleIdentifier" . ,(application-identifier application))
       ("CFBundleVersion" . ,version)
       ("CFBundleShortVersionString" . ,version)
       ("CFBundleExecutable" . ,(entry-point-executable entry-point))
       ("CFBundlePackageType" . "APPL")
       ("CFBundleInfoDictionaryVersion" . "6.0")
       ("CFBundleIconFile" . ,(and (application-icons application)
                                   (application-name application)))
       ("LSMinimumSystemVersion"
        . ,(macos-app-backend-minimum-system-version backend))
       ("NSHighResolutionCapable" . :true)
       ("CFBundleURLTypes" . ,(url-types application))))))

;;; launchd agents

(defun installed-path (path backend)
  "The absolute path of PATH, a path in the package, once it is installed."
  (format nil "~A/~A"
          (string-right-trim "/" (macos-app-backend-install-location backend))
          (string-right-trim "/" path)))

(defun service-label (application service backend)
  "The launchd label of SERVICE, which also names its file."
  (format nil "~A.~A"
          (or (application-identifier application)
              (invalid application backend (missing-identifier application)))
          (service-name service)))

(defun service-command (application service backend)
  "The words of the command SERVICE runs, the program by absolute path."
  (let* ((entry-point
           (or (find (service-entry-point service)
                     (application-entry-points application)
                     :key #'entry-point-name :test #'equal)
               (invalid application backend
                        (problem :unknown-entry-point service
                                 (format nil "there is no entry point named ~A"
                                         (service-entry-point service))))))
         (path
           (or (entry-point-path entry-point application backend)
               (invalid application backend
                        (problem :missing-executable entry-point
                                 (format nil "no :program payload holds the executable ~A"
                                         (entry-point-executable entry-point)))))))
    (cons (installed-path path backend)
          (append (entry-point-arguments entry-point)
                  (service-arguments service)))))

(defun keep-alive (service)
  "The value of KeepAlive: when launchd starts SERVICE again."
  (ecase (service-restart service)
    (:never :false)
    (:on-failure '(:dict ("SuccessfulExit" . :false)))
    (:always :true)))

(defun launchd-plist (application service backend)
  "The text of the launchd agent of SERVICE, a service of APPLICATION, or NIL for
a system-scope service: a daemon cannot be installed by an .app."
  (when (eq (service-scope service) :user)
    (let ((environment (service-environment service))
          (role (service-working-directory service)))
      (plist-text
       `(:dict
         ("Label" . ,(service-label application service backend))
         ("ProgramArguments"
          :array ,@(service-command application service backend))
         ("RunAtLoad" . ,(if (eq (service-start service) :auto) :true :false))
         ("KeepAlive" . ,(keep-alive service))
         ("ThrottleInterval" . ,(service-restart-delay service))
         ("EnvironmentVariables" . ,(and environment `(:dict ,@environment)))
         ("WorkingDirectory"
          . ,(and role (installed-path (role-directory backend application role)
                                       backend))))))))
