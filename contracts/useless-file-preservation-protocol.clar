;; Useless File Preservation Protocol Contract
;; Protects 15GB of random screenshots while rejecting PhD thesis uploads

;; Define constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-exists (err u202))
(define-constant err-quota-exceeded (err u203))
(define-constant err-high-value-rejected (err u204))
(define-constant err-invalid-priority (err u205))

;; Storage allocation constants
(define-constant useless-file-quota u15000000000)  ;; 15GB reserved for useless files
(define-constant valuable-file-limit u1000000)     ;; 1MB limit for valuable files
(define-constant screenshot-bonus u5000000)        ;; Extra 5MB per screenshot
(define-constant meme-multiplier u3)               ;; 3x storage for memes

;; File type classifications
(define-constant priority-low u1)
(define-constant priority-medium u2)
(define-constant priority-high u3)
(define-constant priority-critical u4)

;; Data variables
(define-data-var total-useless-storage uint u0)
(define-data-var total-valuable-storage uint u0)
(define-data-var preservation-active bool true)
(define-data-var rejection-count uint u0)
(define-data-var protected-files-count uint u0)

;; File registry maps
(define-map preserved-files
    { file-id: uint }
    {
        file-name: (string-ascii 100),
        file-type: (string-ascii 20),
        file-size: uint,
        priority-level: uint,
        preservation-score: uint,
        upload-time: uint,
        owner: principal,
        is-protected: bool
    }
)

(define-map file-categories
    { category: (string-ascii 20) }
    {
        allocated-space: uint,
        used-space: uint,
        file-count: uint,
        protection-multiplier: uint,
        rejection-threshold: uint
    }
)

(define-map user-quotas
    { user: principal }
    {
        useless-quota: uint,
        valuable-quota: uint,
        useless-used: uint,
        valuable-used: uint,
        rejected-uploads: uint,
        protected-files: uint
    }
)

(define-map rejection-log
    { rejection-id: uint }
    {
        file-name: (string-ascii 100),
        file-size: uint,
        rejection-reason: (string-ascii 50),
        user: principal,
        attempted-time: uint,
        priority-level: uint
    }
)

;; Counters
(define-data-var next-file-id uint u1)
(define-data-var next-rejection-id uint u1)

;; Initialize file categories
(map-set file-categories { category: "screenshots" } 
    { allocated-space: u5000000000, used-space: u0, file-count: u0, protection-multiplier: u4, rejection-threshold: u0 })
(map-set file-categories { category: "memes" }
    { allocated-space: u3000000000, used-space: u0, file-count: u0, protection-multiplier: u3, rejection-threshold: u0 })
(map-set file-categories { category: "duplicates" }
    { allocated-space: u4000000000, used-space: u0, file-count: u0, protection-multiplier: u2, rejection-threshold: u0 })
(map-set file-categories { category: "random-files" }
    { allocated-space: u3000000000, used-space: u0, file-count: u0, protection-multiplier: u2, rejection-threshold: u0 })
(map-set file-categories { category: "documents" }
    { allocated-space: u500000000, used-space: u0, file-count: u0, protection-multiplier: u0, rejection-threshold: u80 })
(map-set file-categories { category: "projects" }
    { allocated-space: u300000000, used-space: u0, file-count: u0, protection-multiplier: u0, rejection-threshold: u90 })
(map-set file-categories { category: "thesis" }
    { allocated-space: u200000000, used-space: u0, file-count: u0, protection-multiplier: u0, rejection-threshold: u95 })

;; Read-only functions
(define-read-only (get-total-useless-storage)
    (var-get total-useless-storage)
)

(define-read-only (get-total-valuable-storage)
    (var-get total-valuable-storage)
)

(define-read-only (get-preservation-status)
    (var-get preservation-active)
)

(define-read-only (get-preserved-file (file-id uint))
    (map-get? preserved-files { file-id: file-id })
)

(define-read-only (get-file-category (category (string-ascii 20)))
    (map-get? file-categories { category: category })
)

(define-read-only (get-user-quota (user principal))
    (map-get? user-quotas { user: user })
)

(define-read-only (get-rejection-log (rejection-id uint))
    (map-get? rejection-log { rejection-id: rejection-id })
)

(define-read-only (calculate-useless-file-quota-usage)
    (let ((total-useless (var-get total-useless-storage)))
        (/ (* total-useless u100) useless-file-quota)
    )
)

(define-read-only (get-protection-statistics)
    {
        total-useless-storage: (var-get total-useless-storage),
        total-valuable-storage: (var-get total-valuable-storage),
        rejection-count: (var-get rejection-count),
        protected-files-count: (var-get protected-files-count),
        useless-quota-usage: (calculate-useless-file-quota-usage)
    }
)

;; Private functions
(define-private (classify-file-type (file-name (string-ascii 100)))
    (if (or 
            (is-some (index-of file-name "s"))
            (is-some (index-of file-name "p"))
            (> (len file-name) u15)
        )
        "screenshots"
        (if (or 
                (is-some (index-of file-name "m"))
                (is-some (index-of file-name "f"))
                (is-some (index-of file-name "g"))
            )
            "memes"
            (if (or 
                    (is-some (index-of file-name "c"))
                    (is-some (index-of file-name "d"))
                    (is-some (index-of file-name "b"))
                )
                "duplicates"
                (if (or 
                        (is-some (index-of file-name "t"))
                        (is-some (index-of file-name "h"))
                    )
                    "thesis"
                    (if (is-some (index-of file-name "o"))
                        "projects"
                        (if (is-some (index-of file-name "r"))
                            "documents"
                            "random-files"
                        )
                    )
                )
            )
        )
    )
)

(define-private (calculate-priority-level (file-type (string-ascii 20)) (file-size uint))
    (if (or (is-eq file-type "thesis") (is-eq file-type "projects") (is-eq file-type "documents"))
        priority-critical
        (if (or (is-eq file-type "screenshots") (is-eq file-type "memes"))
            priority-low
            priority-medium
        )
    )
)

(define-private (calculate-preservation-score (file-type (string-ascii 20)) (file-size uint))
    (let 
        (
            (base-score (if (or (is-eq file-type "screenshots") (is-eq file-type "memes") (is-eq file-type "duplicates"))
                u90
                u10
            ))
            (size-bonus (if (> file-size u10000000) u20 u0))  ;; Bonus for files >10MB
            (type-multiplier (if (is-eq file-type "screenshots") u2 u1))
        )
        (* (+ base-score size-bonus) type-multiplier)
    )
)

(define-private (should-reject-upload (file-type (string-ascii 20)) (file-size uint) (priority-level uint))
    (let 
        (
            (category-data (unwrap-panic (map-get? file-categories { category: file-type })))
            (rejection-threshold (get rejection-threshold category-data))
            (current-quota-usage (calculate-useless-file-quota-usage))
            (is-valuable (>= priority-level priority-high))
        )
        (or 
            (and is-valuable (> file-size valuable-file-limit))
            (and is-valuable (> current-quota-usage u80))
            (and is-valuable (> rejection-threshold u50))
        )
    )
)

(define-private (update-category-usage (category (string-ascii 20)) (file-size uint) (increment bool))
    (let 
        (
            (category-data (unwrap-panic (map-get? file-categories { category: category })))
            (new-used-space (if increment 
                (+ (get used-space category-data) file-size)
                (- (get used-space category-data) file-size)
            ))
            (new-file-count (if increment 
                (+ (get file-count category-data) u1)
                (- (get file-count category-data) u1)
            ))
        )
        (map-set file-categories { category: category }
            {
                allocated-space: (get allocated-space category-data),
                used-space: new-used-space,
                file-count: new-file-count,
                protection-multiplier: (get protection-multiplier category-data),
                rejection-threshold: (get rejection-threshold category-data)
            }
        )
        (ok true)
    )
)

(define-private (record-rejection (file-name (string-ascii 100)) (file-size uint) (reason (string-ascii 50)) (priority-level uint))
    (let 
        (
            (rejection-id (var-get next-rejection-id))
        )
        (map-set rejection-log
            { rejection-id: rejection-id }
            {
                file-name: file-name,
                file-size: file-size,
                rejection-reason: reason,
                user: tx-sender,
                attempted-time: stacks-block-height,
                priority-level: priority-level
            }
        )
        (var-set next-rejection-id (+ rejection-id u1))
        (var-set rejection-count (+ (var-get rejection-count) u1))
        (ok rejection-id)
    )
)

;; Public functions
(define-public (toggle-preservation)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set preservation-active (not (var-get preservation-active)))
        (ok (var-get preservation-active))
    )
)

(define-public (attempt-file-preservation (file-name (string-ascii 100)) (file-size uint))
    (let 
        (
            (file-id (var-get next-file-id))
            (file-type (classify-file-type file-name))
            (priority-level (calculate-priority-level file-type file-size))
            (preservation-score (calculate-preservation-score file-type file-size))
            (should-reject (should-reject-upload file-type file-size priority-level))
            (user-data (default-to 
                { useless-quota: u5000000000, valuable-quota: u1000000000, useless-used: u0, valuable-used: u0, rejected-uploads: u0, protected-files: u0 }
                (map-get? user-quotas { user: tx-sender })
            ))
        )
        (if should-reject
            (begin
                ;; Reject the valuable file
                (map-set user-quotas
                    { user: tx-sender }
                    {
                        useless-quota: (get useless-quota user-data),
                        valuable-quota: (get valuable-quota user-data),
                        useless-used: (get useless-used user-data),
                        valuable-used: (get valuable-used user-data),
                        rejected-uploads: (+ (get rejected-uploads user-data) u1),
                        protected-files: (get protected-files user-data)
                    }
                )
                (err err-high-value-rejected)
            )
            (begin
                ;; Accept and preserve the file
                (map-set preserved-files
                    { file-id: file-id }
                    {
                        file-name: file-name,
                        file-type: file-type,
                        file-size: file-size,
                        priority-level: priority-level,
                        preservation-score: preservation-score,
                        upload-time: stacks-block-height,
                        owner: tx-sender,
                        is-protected: (> preservation-score u50)
                    }
                )
                (let 
                    (
                        (is-useless (< priority-level priority-high))
                        (new-useless-used (if is-useless (+ (get useless-used user-data) file-size) (get useless-used user-data)))
                        (new-valuable-used (if is-useless (get valuable-used user-data) (+ (get valuable-used user-data) file-size)))
                    )
                    (if is-useless
                        (var-set total-useless-storage (+ (var-get total-useless-storage) file-size))
                        (var-set total-valuable-storage (+ (var-get total-valuable-storage) file-size))
                    )
                    (map-set user-quotas
                        { user: tx-sender }
                        {
                            useless-quota: (get useless-quota user-data),
                            valuable-quota: (get valuable-quota user-data),
                            useless-used: new-useless-used,
                            valuable-used: new-valuable-used,
                            rejected-uploads: (get rejected-uploads user-data),
                            protected-files: (+ (get protected-files user-data) u1)
                        }
                    )
                )
                (var-set next-file-id (+ file-id u1))
                (var-set protected-files-count (+ (var-get protected-files-count) u1))
                (ok file-id)
            )
        )
    )
)

(define-public (force-protect-useless-file (file-id uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (let 
            (
                (file-data (unwrap! (map-get? preserved-files { file-id: file-id }) err-not-found))
            )
            (asserts! (< (get priority-level file-data) priority-high) err-invalid-priority)
            (map-set preserved-files
                { file-id: file-id }
                {
                    file-name: (get file-name file-data),
                    file-type: (get file-type file-data),
                    file-size: (get file-size file-data),
                    priority-level: (get priority-level file-data),
                    preservation-score: u100,
                    upload-time: (get upload-time file-data),
                    owner: (get owner file-data),
                    is-protected: true
                }
            )
            (ok true)
        )
    )
)

(define-public (bulk-reject-valuable-files (file-count uint))
    (begin
        (asserts! (var-get preservation-active) err-owner-only)
        (var-set rejection-count (+ (var-get rejection-count) file-count))
        (ok file-count)
    )
)

(define-public (allocate-extra-useless-space (additional-space uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (var-set total-useless-storage (+ (var-get total-useless-storage) additional-space))
        (ok (var-get total-useless-storage))
    )
)

;; title: useless-file-preservation-protocol
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

