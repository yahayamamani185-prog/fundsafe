;; Milestone Manager Smart Contract
;; Manages project milestones, deliverables, and verification workflows

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_MILESTONE_NOT_FOUND (err u201))
(define-constant ERR_INVALID_STATUS (err u202))
(define-constant ERR_DEADLINE_PASSED (err u203))
(define-constant ERR_ALREADY_SUBMITTED (err u204))
(define-constant ERR_INVALID_MILESTONE (err u205))
(define-constant ERR_PROJECT_NOT_ACTIVE (err u206))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u207))
(define-constant ERR_MILESTONE_COMPLETED (err u208))

;; Data Structures
(define-map milestones
    { project-id: uint, milestone-id: uint }
    {
        title: (string-ascii 100),
        description: (string-ascii 500),
        payment-amount: uint,
        deadline-blocks: uint,
        status: (string-ascii 20),
        created-at: uint,
        contractor: (optional principal),
        deliverables-hash: (optional (buff 32)),
        submission-timestamp: (optional uint),
        completion-percentage: uint
    }
)

(define-map project-milestones
    { project-id: uint }
    {
        total-milestones: uint,
        completed-milestones: uint,
        total-milestone-value: uint,
        next-milestone-id: uint
    }
)

(define-map milestone-deliverables
    { project-id: uint, milestone-id: uint }
    {
        deliverable-count: uint,
        submission-notes: (string-ascii 500),
        review-notes: (optional (string-ascii 500)),
        quality-score: (optional uint)
    }
)

(define-map milestone-timeline
    { project-id: uint, milestone-id: uint }
    {
        start-block: uint,
        estimated-completion: uint,
        actual-completion: (optional uint),
        extension-requests: uint,
        approved-extensions: uint
    }
)

;; Data Variables
(define-data-var total-milestones-created uint u0)
(define-data-var total-milestones-completed uint u0)

;; Private Functions
(define-private (is-milestone-deadline-valid (deadline-blocks uint))
    (> deadline-blocks burn-block-height)
)

(define-private (calculate-milestone-progress (project-id uint))
    (match (map-get? project-milestones { project-id: project-id })
        project-data
        (if (> (get total-milestones project-data) u0)
            (/ (* (get completed-milestones project-data) u100) (get total-milestones project-data))
            u0
        )
        u0
    )
)

(define-private (is-milestone-overdue (project-id uint) (milestone-id uint))
    (match (map-get? milestones { project-id: project-id, milestone-id: milestone-id })
        milestone
        (> burn-block-height (get deadline-blocks milestone))
        false
    )
)

(define-private (update-project-progress (project-id uint))
    (let
        (
            (current-data (default-to
                { total-milestones: u0, completed-milestones: u0, total-milestone-value: u0, next-milestone-id: u1 }
                (map-get? project-milestones { project-id: project-id })
            ))
        )
        (map-set project-milestones
            { project-id: project-id }
            (merge current-data { completed-milestones: (+ (get completed-milestones current-data) u1) })
        )
    )
)

;; Public Functions

;; Create a new milestone for a project
(define-public (create-milestone 
    (project-id uint) 
    (title (string-ascii 100)) 
    (description (string-ascii 500)) 
    (payment-amount uint) 
    (deadline-blocks uint)
    (contractor principal)
)
    (let
        (
            (project-data (default-to
                { total-milestones: u0, completed-milestones: u0, total-milestone-value: u0, next-milestone-id: u1 }
                (map-get? project-milestones { project-id: project-id })
            ))
            (milestone-id (get next-milestone-id project-data))
        )
        (asserts! (> payment-amount u0) ERR_INSUFFICIENT_PAYMENT)
        (asserts! (is-milestone-deadline-valid deadline-blocks) ERR_DEADLINE_PASSED)
        
        ;; Create milestone record
        (map-set milestones
            { project-id: project-id, milestone-id: milestone-id }
            {
                title: title,
                description: description,
                payment-amount: payment-amount,
                deadline-blocks: deadline-blocks,
                status: "active",
                created-at: burn-block-height,
                contractor: (some contractor),
                deliverables-hash: none,
                submission-timestamp: none,
                completion-percentage: u0
            }
        )
        
        ;; Initialize deliverables tracking
        (map-set milestone-deliverables
            { project-id: project-id, milestone-id: milestone-id }
            {
                deliverable-count: u0,
                submission-notes: "",
                review-notes: none,
                quality-score: none
            }
        )
        
        ;; Initialize timeline tracking
        (map-set milestone-timeline
            { project-id: project-id, milestone-id: milestone-id }
            {
                start-block: burn-block-height,
                estimated-completion: deadline-blocks,
                actual-completion: none,
                extension-requests: u0,
                approved-extensions: u0
            }
        )
        
        ;; Update project milestone tracking
        (map-set project-milestones
            { project-id: project-id }
            {
                total-milestones: (+ (get total-milestones project-data) u1),
                completed-milestones: (get completed-milestones project-data),
                total-milestone-value: (+ (get total-milestone-value project-data) payment-amount),
                next-milestone-id: (+ milestone-id u1)
            }
        )
        
        (var-set total-milestones-created (+ (var-get total-milestones-created) u1))
        
        (ok milestone-id)
    )
)

;; Submit deliverables for a milestone
(define-public (submit-deliverables 
    (project-id uint) 
    (milestone-id uint) 
    (deliverables-hash (buff 32))
    (submission-notes (string-ascii 500))
    (completion-percentage uint)
)
    (let
        (
            (milestone (unwrap! (map-get? milestones { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
            (deliverables (unwrap! (map-get? milestone-deliverables { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
        )
        (asserts! (is-eq (some tx-sender) (get contractor milestone)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status milestone) "active") ERR_INVALID_STATUS)
        (asserts! (is-none (get deliverables-hash milestone)) ERR_ALREADY_SUBMITTED)
        (asserts! (<= completion-percentage u100) ERR_INVALID_MILESTONE)
        
        ;; Update milestone with submission details
        (map-set milestones
            { project-id: project-id, milestone-id: milestone-id }
            (merge milestone {
                deliverables-hash: (some deliverables-hash),
                submission-timestamp: (some burn-block-height),
                completion-percentage: completion-percentage,
                status: "submitted"
            })
        )
        
        ;; Update deliverables tracking
        (map-set milestone-deliverables
            { project-id: project-id, milestone-id: milestone-id }
            (merge deliverables {
                deliverable-count: (+ (get deliverable-count deliverables) u1),
                submission-notes: submission-notes
            })
        )
        
        (ok true)
    )
)

;; Review and approve milestone
(define-public (review-milestone 
    (project-id uint) 
    (milestone-id uint) 
    (approved bool)
    (review-notes (string-ascii 500))
    (quality-score uint)
)
    (let
        (
            (milestone (unwrap! (map-get? milestones { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
            (deliverables (unwrap! (map-get? milestone-deliverables { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
            (timeline (unwrap! (map-get? milestone-timeline { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
        )
        (asserts! (is-eq (get status milestone) "submitted") ERR_INVALID_STATUS)
        (asserts! (<= quality-score u100) ERR_INVALID_MILESTONE)
        
        ;; Update milestone status based on review
        (map-set milestones
            { project-id: project-id, milestone-id: milestone-id }
            (merge milestone {
                status: (if approved "completed" "rejected")
            })
        )
        
        ;; Update deliverables with review
        (map-set milestone-deliverables
            { project-id: project-id, milestone-id: milestone-id }
            (merge deliverables {
                review-notes: (some review-notes),
                quality-score: (some quality-score)
            })
        )
        
        ;; Update timeline with completion
        (if approved
            (begin
                (map-set milestone-timeline
                    { project-id: project-id, milestone-id: milestone-id }
                    (merge timeline { actual-completion: (some burn-block-height) })
                )
                (update-project-progress project-id)
                (var-set total-milestones-completed (+ (var-get total-milestones-completed) u1))
            )
            true
        )
        
        (ok approved)
    )
)

;; Request deadline extension
(define-public (request-extension 
    (project-id uint) 
    (milestone-id uint) 
    (additional-blocks uint)
    (justification (string-ascii 300))
)
    (let
        (
            (milestone (unwrap! (map-get? milestones { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
            (timeline (unwrap! (map-get? milestone-timeline { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
        )
        (asserts! (is-eq (some tx-sender) (get contractor milestone)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status milestone) "active") ERR_INVALID_STATUS)
        (asserts! (> additional-blocks u0) ERR_INVALID_MILESTONE)
        
        ;; Update timeline with extension request
        (map-set milestone-timeline
            { project-id: project-id, milestone-id: milestone-id }
            (merge timeline {
                extension-requests: (+ (get extension-requests timeline) u1)
            })
        )
        
        (ok true)
    )
)

;; Approve deadline extension (client only)
(define-public (approve-extension 
    (project-id uint) 
    (milestone-id uint) 
    (additional-blocks uint)
)
    (let
        (
            (milestone (unwrap! (map-get? milestones { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
            (timeline (unwrap! (map-get? milestone-timeline { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
        )
        (asserts! (is-eq (get status milestone) "active") ERR_INVALID_STATUS)
        (asserts! (> additional-blocks u0) ERR_INVALID_MILESTONE)
        
        ;; Update milestone deadline
        (map-set milestones
            { project-id: project-id, milestone-id: milestone-id }
            (merge milestone {
                deadline-blocks: (+ (get deadline-blocks milestone) additional-blocks)
            })
        )
        
        ;; Update timeline
        (map-set milestone-timeline
            { project-id: project-id, milestone-id: milestone-id }
            (merge timeline {
                approved-extensions: (+ (get approved-extensions timeline) u1),
                estimated-completion: (+ (get estimated-completion timeline) additional-blocks)
            })
        )
        
        (ok true)
    )
)

;; Cancel milestone
(define-public (cancel-milestone (project-id uint) (milestone-id uint))
    (let
        (
            (milestone (unwrap! (map-get? milestones { project-id: project-id, milestone-id: milestone-id }) ERR_MILESTONE_NOT_FOUND))
        )
        (asserts! (not (is-eq (get status milestone) "completed")) ERR_MILESTONE_COMPLETED)
        
        ;; Update milestone status
        (map-set milestones
            { project-id: project-id, milestone-id: milestone-id }
            (merge milestone { status: "cancelled" })
        )
        
        (ok true)
    )
)

;; Read-only Functions

(define-read-only (get-milestone (project-id uint) (milestone-id uint))
    (map-get? milestones { project-id: project-id, milestone-id: milestone-id })
)

(define-read-only (get-project-milestones (project-id uint))
    (map-get? project-milestones { project-id: project-id })
)

(define-read-only (get-milestone-deliverables (project-id uint) (milestone-id uint))
    (map-get? milestone-deliverables { project-id: project-id, milestone-id: milestone-id })
)

(define-read-only (get-milestone-timeline (project-id uint) (milestone-id uint))
    (map-get? milestone-timeline { project-id: project-id, milestone-id: milestone-id })
)

(define-read-only (get-project-progress (project-id uint))
    (calculate-milestone-progress project-id)
)

(define-read-only (is-milestone-overdue-check (project-id uint) (milestone-id uint))
    (is-milestone-overdue project-id milestone-id)
)

(define-read-only (get-total-milestones)
    (var-get total-milestones-created)
)

(define-read-only (get-completed-milestones)
    (var-get total-milestones-completed)
)

(define-read-only (get-milestone-status (project-id uint) (milestone-id uint))
    (match (map-get? milestones { project-id: project-id, milestone-id: milestone-id })
        milestone
        (ok (get status milestone))
        ERR_MILESTONE_NOT_FOUND
    )
)

