;; Budget Escrow Smart Contract
;; Manages fund deposits, releases, and multi-party verification for milestone-based payments

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_PROJECT_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_PROJECT_COMPLETED (err u103))
(define-constant ERR_INVALID_AMOUNT (err u104))
(define-constant ERR_ALREADY_EXISTS (err u105))
(define-constant ERR_INVALID_STATUS (err u106))
(define-constant ERR_TIMEOUT_NOT_REACHED (err u107))
(define-constant ERR_ALREADY_APPROVED (err u108))

;; Data Structures
(define-map projects
    { project-id: uint }
    {
        client: principal,
        contractor: (optional principal),
        arbiter: (optional principal),
        total-budget: uint,
        remaining-budget: uint,
        title: (string-ascii 100),
        status: (string-ascii 20),
        created-at: uint,
        timeout-blocks: uint,
        requires-arbiter: bool
    }
)

(define-map project-funds
    { project-id: uint }
    { deposited-amount: uint }
)

(define-map project-approvals
    { project-id: uint, milestone-id: uint }
    {
        client-approved: bool,
        contractor-submitted: bool,
        arbiter-approved: bool,
        approval-count: uint
    }
)

(define-map project-expenses
    { project-id: uint }
    {
        total-spent: uint,
        expense-count: uint
    }
)

;; Data Variables
(define-data-var next-project-id uint u1)
(define-data-var contract-fee-percentage uint u2) ;; 2% platform fee
(define-data-var total-platform-fees uint u0)

;; Private Functions
(define-private (calculate-platform-fee (amount uint))
    (/ (* amount (var-get contract-fee-percentage)) u100)
)

(define-private (is-project-participant (project-id uint) (user principal))
    (match (map-get? projects { project-id: project-id })
        project
        (or 
            (is-eq user (get client project))
            (is-eq (some user) (get contractor project))
            (is-eq (some user) (get arbiter project))
        )
        false
    )
)

(define-private (is-project-active (project-id uint))
    (match (map-get? projects { project-id: project-id })
        project
        (is-eq (get status project) "active")
        false
    )
)

(define-private (get-required-approvals (project-id uint))
    (match (map-get? projects { project-id: project-id })
        project
        (if (get requires-arbiter project) u3 u2)
        u0
    )
)

;; Public Functions

;; Create a new escrow project
(define-public (create-project (budget uint) (title (string-ascii 100)) (timeout-blocks uint) (requires-arbiter bool))
    (let
        (
            (project-id (var-get next-project-id))
            (platform-fee (calculate-platform-fee budget))
            (net-budget (- budget platform-fee))
        )
        (asserts! (> budget u0) ERR_INVALID_AMOUNT)
        (try! (stx-transfer? budget tx-sender (as-contract tx-sender)))
        
        ;; Create project record
        (map-set projects
            { project-id: project-id }
            {
                client: tx-sender,
                contractor: none,
                arbiter: none,
                total-budget: net-budget,
                remaining-budget: net-budget,
                title: title,
                status: "pending",
                created-at: burn-block-height,
                timeout-blocks: timeout-blocks,
                requires-arbiter: requires-arbiter
            }
        )
        
        ;; Record fund deposit
        (map-set project-funds
            { project-id: project-id }
            { deposited-amount: net-budget }
        )
        
        ;; Initialize expenses tracking
        (map-set project-expenses
            { project-id: project-id }
            { total-spent: u0, expense-count: u0 }
        )
        
        ;; Update platform fees
        (var-set total-platform-fees (+ (var-get total-platform-fees) platform-fee))
        (var-set next-project-id (+ project-id u1))
        
        (ok project-id)
    )
)

;; Register contractor for a project
(define-public (register-contractor (project-id uint) (contractor principal))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
        )
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status project) "pending") ERR_INVALID_STATUS)
        
        (map-set projects
            { project-id: project-id }
            (merge project { contractor: (some contractor), status: "active" })
        )
        
        (ok true)
    )
)

;; Register arbiter for a project (optional)
(define-public (register-arbiter (project-id uint) (arbiter principal))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
        )
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (get requires-arbiter project) ERR_UNAUTHORIZED)
        (asserts! (is-none (get arbiter project)) ERR_ALREADY_EXISTS)
        
        (map-set projects
            { project-id: project-id }
            (merge project { arbiter: (some arbiter) })
        )
        
        (ok true)
    )
)

;; Submit milestone completion (contractor only)
(define-public (submit-milestone (project-id uint) (milestone-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
            (current-approval (default-to 
                { client-approved: false, contractor-submitted: false, arbiter-approved: false, approval-count: u0 }
                (map-get? project-approvals { project-id: project-id, milestone-id: milestone-id })
            ))
        )
        (asserts! (is-eq (some tx-sender) (get contractor project)) ERR_UNAUTHORIZED)
        (asserts! (is-project-active project-id) ERR_INVALID_STATUS)
        (asserts! (not (get contractor-submitted current-approval)) ERR_ALREADY_EXISTS)
        
        (map-set project-approvals
            { project-id: project-id, milestone-id: milestone-id }
            (merge current-approval { contractor-submitted: true })
        )
        
        (ok true)
    )
)

;; Approve milestone (client)
(define-public (approve-milestone (project-id uint) (milestone-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
            (current-approval (unwrap! 
                (map-get? project-approvals { project-id: project-id, milestone-id: milestone-id })
                ERR_PROJECT_NOT_FOUND
            ))
        )
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (is-project-active project-id) ERR_INVALID_STATUS)
        (asserts! (get contractor-submitted current-approval) ERR_INVALID_STATUS)
        (asserts! (not (get client-approved current-approval)) ERR_ALREADY_APPROVED)
        
        (let
            (
                (new-approval-count (+ (get approval-count current-approval) u1))
                (updated-approval (merge current-approval 
                    { client-approved: true, approval-count: new-approval-count }
                ))
            )
            (map-set project-approvals
                { project-id: project-id, milestone-id: milestone-id }
                updated-approval
            )
            
            (ok true)
        )
    )
)

;; Approve milestone (arbiter)
(define-public (arbiter-approve-milestone (project-id uint) (milestone-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
            (current-approval (unwrap! 
                (map-get? project-approvals { project-id: project-id, milestone-id: milestone-id })
                ERR_PROJECT_NOT_FOUND
            ))
        )
        (asserts! (is-eq (some tx-sender) (get arbiter project)) ERR_UNAUTHORIZED)
        (asserts! (is-project-active project-id) ERR_INVALID_STATUS)
        (asserts! (get contractor-submitted current-approval) ERR_INVALID_STATUS)
        (asserts! (not (get arbiter-approved current-approval)) ERR_ALREADY_APPROVED)
        
        (let
            (
                (new-approval-count (+ (get approval-count current-approval) u1))
                (updated-approval (merge current-approval 
                    { arbiter-approved: true, approval-count: new-approval-count }
                ))
            )
            (map-set project-approvals
                { project-id: project-id, milestone-id: milestone-id }
                updated-approval
            )
            
            (ok true)
        )
    )
)

;; Release funds for approved milestone
(define-public (release-funds (project-id uint) (milestone-id uint) (amount uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
            (approval (unwrap! 
                (map-get? project-approvals { project-id: project-id, milestone-id: milestone-id })
                ERR_PROJECT_NOT_FOUND
            ))
            (required-approvals (get-required-approvals project-id))
            (contractor (unwrap! (get contractor project) ERR_PROJECT_NOT_FOUND))
            (expenses (default-to 
                { total-spent: u0, expense-count: u0 }
                (map-get? project-expenses { project-id: project-id })
            ))
        )
        (asserts! (is-project-participant project-id tx-sender) ERR_UNAUTHORIZED)
        (asserts! (>= (get approval-count approval) required-approvals) ERR_UNAUTHORIZED)
        (asserts! (<= amount (get remaining-budget project)) ERR_INSUFFICIENT_FUNDS)
        
        ;; Transfer funds to contractor
        (try! (as-contract (stx-transfer? amount tx-sender contractor)))
        
        ;; Update project budget
        (map-set projects
            { project-id: project-id }
            (merge project { remaining-budget: (- (get remaining-budget project) amount) })
        )
        
        ;; Update expenses
        (map-set project-expenses
            { project-id: project-id }
            { 
                total-spent: (+ (get total-spent expenses) amount),
                expense-count: (+ (get expense-count expenses) u1)
            }
        )
        
        (ok amount)
    )
)

;; Complete project
(define-public (complete-project (project-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
        )
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! (is-project-active project-id) ERR_INVALID_STATUS)
        
        ;; Return remaining funds to client
        (if (> (get remaining-budget project) u0)
            (try! (as-contract (stx-transfer? (get remaining-budget project) tx-sender (get client project))))
            true
        )
        
        (map-set projects
            { project-id: project-id }
            (merge project { status: "completed", remaining-budget: u0 })
        )
        
        (ok true)
    )
)

;; Emergency refund (timeout mechanism)
(define-public (emergency-refund (project-id uint))
    (let
        (
            (project (unwrap! (map-get? projects { project-id: project-id }) ERR_PROJECT_NOT_FOUND))
            (timeout-reached (>= burn-block-height (+ (get created-at project) (get timeout-blocks project))))
        )
        (asserts! (is-eq tx-sender (get client project)) ERR_UNAUTHORIZED)
        (asserts! timeout-reached ERR_TIMEOUT_NOT_REACHED)
        (asserts! (is-project-active project-id) ERR_INVALID_STATUS)
        
        ;; Refund remaining budget to client
        (try! (as-contract (stx-transfer? (get remaining-budget project) tx-sender (get client project))))
        
        (map-set projects
            { project-id: project-id }
            (merge project { status: "refunded", remaining-budget: u0 })
        )
        
        (ok (get remaining-budget project))
    )
)

;; Read-only Functions

(define-read-only (get-project (project-id uint))
    (map-get? projects { project-id: project-id })
)

(define-read-only (get-project-funds (project-id uint))
    (map-get? project-funds { project-id: project-id })
)

(define-read-only (get-milestone-approvals (project-id uint) (milestone-id uint))
    (map-get? project-approvals { project-id: project-id, milestone-id: milestone-id })
)

(define-read-only (get-project-expenses (project-id uint))
    (map-get? project-expenses { project-id: project-id })
)

(define-read-only (get-next-project-id)
    (var-get next-project-id)
)

(define-read-only (get-platform-fees)
    (var-get total-platform-fees)
)

;; title: budget-escrow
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

