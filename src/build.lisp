(in-package #:app-package-backend-macos)

;; The protocol's :around method has validated APPLICATION, made
;; OUTPUT-DIRECTORY and settled what happens to an existing package.
(defmethod build-package (application (backend macos-app-backend)
                          &key output-directory overwrite)
  (declare (ignore overwrite))
  (let ((tree (stage-application application backend))
        (path (merge-pathnames (package-file-name application backend)
                               output-directory)))
    (ecase (macos-app-backend-archive backend)
      (:tar.gz
       (let ((octets (compression-protocol:write-archive-bytes
                      (tree-archive-entries tree :directories t)
                      :format :tar.gz)))
         (with-open-file (out path :direction :output :if-exists :supersede
                                   :element-type '(unsigned-byte 8))
           (write-sequence octets out))))
      ((nil)
       (write-tree tree output-directory)
       (setf path (uiop:ensure-directory-pathname path))))
    (make-package-result :path path :application application
                         :backend backend :tree tree)))
