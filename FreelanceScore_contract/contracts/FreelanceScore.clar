;; title: FreelanceScore
;; version: 1.0.0
;; summary: Freelancer reputation tracking with escrow-based attestation and dispute mechanics
;; description: A smart contract for tracking freelancer delivery reliability, quality ratings,
;;              and client satisfaction with built-in escrow for payments and dispute resolution

;; ============================================
;; Constants
;; ============================================

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_AMOUNT (err u103))
(define-constant ERR_INVALID_RATING (err u104))
(define-constant ERR_INVALID_STATE (err u105))
(define-constant ERR_INSUFFICIENT_FUNDS (err u106))
(define-constant ERR_DISPUTE_EXISTS (err u107))
(define-constant ERR_NO_DISPUTE (err u108))
(define-constant ERR_SELF_HIRE (err u109))
(define-constant ERR_NOT_PARTY (err u110))

;; Job states
(define-constant STATE_CREATED u0)
(define-constant STATE_FUNDED u1)
(define-constant STATE_IN_PROGRESS u2)
(define-constant STATE_DELIVERED u3)
(define-constant STATE_COMPLETED u4)
(define-constant STATE_DISPUTED u5)
(define-constant STATE_CANCELLED u6)
(define-constant STATE_RESOLVED u7)

;; Rating bounds (1-5 stars, stored as u1-u5)
(define-constant MIN_RATING u1)
(define-constant MAX_RATING u5)

;; Dispute resolution outcomes
(define-constant RESOLUTION_FAVOR_CLIENT u0)
(define-constant RESOLUTION_FAVOR_FREELANCER u1)
(define-constant RESOLUTION_SPLIT u2)

;; ============================================
;; Data Variables
;; ============================================

;; Job counter for unique IDs
(define-data-var job-counter uint u0)

;; Dispute counter
(define-data-var dispute-counter uint u0)

;; ============================================
;; Data Maps
;; ============================================

;; Freelancer profiles and reputation scores
(define-map freelancer-profiles
    principal
    {
        registered-at: uint,
        total-jobs: uint,
        completed-jobs: uint,
        total-earnings: uint,
        avg-delivery-score: uint,      ;; 0-100 (percentage of on-time deliveries * 100)
        avg-quality-rating: uint,       ;; 1-500 (rating * 100 for precision)
        avg-satisfaction-rating: uint,  ;; 1-500 (rating * 100 for precision)
        dispute-count: uint,
        disputes-won: uint
    }
)

;; Client profiles
(define-map client-profiles
    principal
    {
        registered-at: uint,
        total-jobs-posted: uint,
        total-spent: uint,
        dispute-count: uint
    }
)

;; Job details with escrow
(define-map jobs
    uint  ;; job-id
    {
        client: principal,
        freelancer: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        budget: uint,
        escrow-amount: uint,
        deadline: uint,                 ;; block height
        state: uint,
        created-at: uint,
        delivered-at: uint,
        completed-at: uint
    }
)

;; Job ratings (after completion)
(define-map job-ratings
    uint  ;; job-id
    {
        delivery-on-time: bool,
        quality-rating: uint,           ;; 1-5
        satisfaction-rating: uint,      ;; 1-5
        client-feedback: (string-ascii 200),
        rated-at: uint
    }
)

;; Disputes
(define-map disputes
    uint  ;; dispute-id
    {
        job-id: uint,
        raised-by: principal,
        reason: (string-ascii 300),
        evidence-hash: (buff 32),       ;; Hash of off-chain evidence
        resolution: (optional uint),
        resolved-by: (optional principal),
        client-share: uint,             ;; Percentage (0-100)
        freelancer-share: uint,         ;; Percentage (0-100)
        created-at: uint,
        resolved-at: uint
    }
)

;; Map job-id to dispute-id
(define-map job-disputes uint uint)

;; Arbitrators who can resolve disputes
(define-map arbitrators principal bool)

;; ============================================
;; Private Functions
;; ============================================

;; Check if caller is the contract owner
(define-private (is-owner)
    (is-eq tx-sender CONTRACT_OWNER)
)

;; Check if caller is an arbitrator
(define-private (is-arbitrator (caller principal))
    (default-to false (map-get? arbitrators caller))
)

;; Calculate new average with new value
(define-private (calculate-new-average (current-avg uint) (current-count uint) (new-value uint))
    (if (is-eq current-count u0)
        new-value
        (/ (+ (* current-avg current-count) new-value) (+ current-count u1))
    )
)

;; Update freelancer stats after job completion
(define-private (update-freelancer-stats
    (freelancer principal)
    (earnings uint)
    (on-time bool)
    (quality uint)
    (satisfaction uint))
    (let (
        (profile (unwrap! (map-get? freelancer-profiles freelancer) ERR_NOT_FOUND))
        (current-jobs (get completed-jobs profile))
        (delivery-score (if on-time u100 u0))
        (new-delivery-avg (calculate-new-average (get avg-delivery-score profile) current-jobs delivery-score))
        (new-quality-avg (calculate-new-average (get avg-quality-rating profile) current-jobs (* quality u100)))
        (new-satisfaction-avg (calculate-new-average (get avg-satisfaction-rating profile) current-jobs (* satisfaction u100)))
    )
        (ok (map-set freelancer-profiles freelancer
            (merge profile {
                completed-jobs: (+ current-jobs u1),
                total-earnings: (+ (get total-earnings profile) earnings),
                avg-delivery-score: new-delivery-avg,
                avg-quality-rating: new-quality-avg,
                avg-satisfaction-rating: new-satisfaction-avg
            })
        ))
    )
)

;; ============================================
;; Public Functions - Registration
;; ============================================

;; Register as a freelancer
(define-public (register-freelancer)
    (let (
        (existing (map-get? freelancer-profiles tx-sender))
    )
        (asserts! (is-none existing) ERR_ALREADY_EXISTS)
        (ok (map-set freelancer-profiles tx-sender {
            registered-at: stacks-block-height,
            total-jobs: u0,
            completed-jobs: u0,
            total-earnings: u0,
            avg-delivery-score: u0,
            avg-quality-rating: u0,
            avg-satisfaction-rating: u0,
            dispute-count: u0,
            disputes-won: u0
        }))
    )
)

;; Register as a client
(define-public (register-client)
    (let (
        (existing (map-get? client-profiles tx-sender))
    )
        (asserts! (is-none existing) ERR_ALREADY_EXISTS)
        (ok (map-set client-profiles tx-sender {
            registered-at: stacks-block-height,
            total-jobs-posted: u0,
            total-spent: u0,
            dispute-count: u0
        }))
    )
)

;; ============================================
;; Public Functions - Job Management
;; ============================================

;; Create a new job and fund escrow
(define-public (create-job
    (freelancer principal)
    (title (string-ascii 100))
    (description (string-ascii 500))
    (budget uint)
    (deadline uint))
    (let (
        (job-id (var-get job-counter))
        (client-profile (unwrap! (map-get? client-profiles tx-sender) ERR_NOT_FOUND))
        (freelancer-profile (unwrap! (map-get? freelancer-profiles freelancer) ERR_NOT_FOUND))
    )
        ;; Validations
        (asserts! (not (is-eq tx-sender freelancer)) ERR_SELF_HIRE)
        (asserts! (> budget u0) ERR_INVALID_AMOUNT)
        (asserts! (> deadline stacks-block-height) ERR_INVALID_AMOUNT)

        ;; Transfer funds to escrow (contract)
        (try! (stx-transfer? budget tx-sender (as-contract tx-sender)))

        ;; Create the job
        (map-set jobs job-id {
            client: tx-sender,
            freelancer: freelancer,
            title: title,
            description: description,
            budget: budget,
            escrow-amount: budget,
            deadline: deadline,
            state: STATE_FUNDED,
            created-at: stacks-block-height,
            delivered-at: u0,
            completed-at: u0
        })

        ;; Update freelancer total jobs
        (map-set freelancer-profiles freelancer
            (merge freelancer-profile { total-jobs: (+ (get total-jobs freelancer-profile) u1) }))

        ;; Update client stats
        (map-set client-profiles tx-sender
            (merge client-profile { total-jobs-posted: (+ (get total-jobs-posted client-profile) u1) }))

        ;; Increment counter
        (var-set job-counter (+ job-id u1))

        (ok job-id)
    )
)

;; Freelancer accepts and starts the job
(define-public (start-job (job-id uint))
    (let (
        (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get freelancer job)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get state job) STATE_FUNDED) ERR_INVALID_STATE)

        (ok (map-set jobs job-id
            (merge job { state: STATE_IN_PROGRESS })))
    )
)

;; Freelancer marks job as delivered
(define-public (deliver-job (job-id uint))
    (let (
        (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get freelancer job)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get state job) STATE_IN_PROGRESS) ERR_INVALID_STATE)

        (ok (map-set jobs job-id
            (merge job {
                state: STATE_DELIVERED,
                delivered-at: stacks-block-height
            })))
    )
)

;; Client approves delivery and releases escrow with rating
(define-public (complete-job
    (job-id uint)
    (quality-rating uint)
    (satisfaction-rating uint)
    (feedback (string-ascii 200)))
    (let (
        (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
        (freelancer (get freelancer job))
        (escrow (get escrow-amount job))
        (deadline (get deadline job))
        (delivered-at (get delivered-at job))
        (on-time (or (is-eq delivered-at u0) (<= delivered-at deadline)))
        (client-profile (unwrap! (map-get? client-profiles tx-sender) ERR_NOT_FOUND))
    )
        ;; Validations
        (asserts! (is-eq tx-sender (get client job)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get state job) STATE_DELIVERED) ERR_INVALID_STATE)
        (asserts! (and (>= quality-rating MIN_RATING) (<= quality-rating MAX_RATING)) ERR_INVALID_RATING)
        (asserts! (and (>= satisfaction-rating MIN_RATING) (<= satisfaction-rating MAX_RATING)) ERR_INVALID_RATING)

        ;; Release escrow to freelancer
        (try! (as-contract (stx-transfer? escrow tx-sender freelancer)))

        ;; Record rating
        (map-set job-ratings job-id {
            delivery-on-time: on-time,
            quality-rating: quality-rating,
            satisfaction-rating: satisfaction-rating,
            client-feedback: feedback,
            rated-at: stacks-block-height
        })

        ;; Update job state
        (map-set jobs job-id
            (merge job {
                state: STATE_COMPLETED,
                escrow-amount: u0,
                completed-at: stacks-block-height
            }))

        ;; Update client total spent
        (map-set client-profiles tx-sender
            (merge client-profile { total-spent: (+ (get total-spent client-profile) escrow) }))

        ;; Update freelancer stats
        (try! (update-freelancer-stats freelancer escrow on-time quality-rating satisfaction-rating))

        (ok true)
    )
)

;; Cancel job (only if not yet started)
(define-public (cancel-job (job-id uint))
    (let (
        (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
        (client (get client job))
        (escrow (get escrow-amount job))
    )
        (asserts! (is-eq tx-sender client) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get state job) STATE_FUNDED) ERR_INVALID_STATE)

        ;; Refund escrow to client
        (try! (as-contract (stx-transfer? escrow tx-sender client)))

        ;; Update job state
        (ok (map-set jobs job-id
            (merge job {
                state: STATE_CANCELLED,
                escrow-amount: u0
            })))
    )
)

;; ============================================
;; Public Functions - Dispute Management
;; ============================================

;; Raise a dispute
(define-public (raise-dispute
    (job-id uint)
    (reason (string-ascii 300))
    (evidence-hash (buff 32)))
    (let (
        (job (unwrap! (map-get? jobs job-id) ERR_NOT_FOUND))
        (dispute-id (var-get dispute-counter))
        (client (get client job))
        (freelancer (get freelancer job))
    )
        ;; Only client or freelancer can raise dispute
        (asserts! (or (is-eq tx-sender client) (is-eq tx-sender freelancer)) ERR_NOT_PARTY)
        ;; Can only dispute during active states
        (asserts! (or
            (is-eq (get state job) STATE_IN_PROGRESS)
            (is-eq (get state job) STATE_DELIVERED)
        ) ERR_INVALID_STATE)
        ;; No existing dispute
        (asserts! (is-none (map-get? job-disputes job-id)) ERR_DISPUTE_EXISTS)

        ;; Create dispute
        (map-set disputes dispute-id {
            job-id: job-id,
            raised-by: tx-sender,
            reason: reason,
            evidence-hash: evidence-hash,
            resolution: none,
            resolved-by: none,
            client-share: u0,
            freelancer-share: u0,
            created-at: stacks-block-height,
            resolved-at: u0
        })

        ;; Link job to dispute
        (map-set job-disputes job-id dispute-id)

        ;; Update job state
        (map-set jobs job-id (merge job { state: STATE_DISPUTED }))

        ;; Update dispute counts
        (match (map-get? client-profiles client)
            cp (map-set client-profiles client
                (merge cp { dispute-count: (+ (get dispute-count cp) u1) }))
            true
        )
        (match (map-get? freelancer-profiles freelancer)
            fp (map-set freelancer-profiles freelancer
                (merge fp { dispute-count: (+ (get dispute-count fp) u1) }))
            true
        )

        ;; Increment counter
        (var-set dispute-counter (+ dispute-id u1))

        (ok dispute-id)
    )
)

;; Resolve dispute (arbitrator only)
(define-public (resolve-dispute
    (dispute-id uint)
    (resolution uint)
    (client-share uint)
    (freelancer-share uint))
    (let (
        (dispute (unwrap! (map-get? disputes dispute-id) ERR_NOT_FOUND))
        (job (unwrap! (map-get? jobs (get job-id dispute)) ERR_NOT_FOUND))
        (escrow (get escrow-amount job))
        (client (get client job))
        (freelancer (get freelancer job))
        (client-amount (/ (* escrow client-share) u100))
        (freelancer-amount (/ (* escrow freelancer-share) u100))
    )
        ;; Only arbitrators can resolve
        (asserts! (is-arbitrator tx-sender) ERR_UNAUTHORIZED)
        ;; Must be in disputed state
        (asserts! (is-eq (get state job) STATE_DISPUTED) ERR_INVALID_STATE)
        ;; Not already resolved
        (asserts! (is-none (get resolution dispute)) ERR_INVALID_STATE)
        ;; Shares must add up to 100
        (asserts! (is-eq (+ client-share freelancer-share) u100) ERR_INVALID_AMOUNT)

        ;; Distribute escrow based on resolution
        (if (> client-amount u0)
            (try! (as-contract (stx-transfer? client-amount tx-sender client)))
            true
        )
        (if (> freelancer-amount u0)
            (try! (as-contract (stx-transfer? freelancer-amount tx-sender freelancer)))
            true
        )

        ;; Update dispute
        (map-set disputes dispute-id
            (merge dispute {
                resolution: (some resolution),
                resolved-by: (some tx-sender),
                client-share: client-share,
                freelancer-share: freelancer-share,
                resolved-at: stacks-block-height
            }))

        ;; Update job
        (map-set jobs (get job-id dispute)
            (merge job {
                state: STATE_RESOLVED,
                escrow-amount: u0,
                completed-at: stacks-block-height
            }))

        ;; Update freelancer disputes-won if they won
        (if (is-eq resolution RESOLUTION_FAVOR_FREELANCER)
            (match (map-get? freelancer-profiles freelancer)
                fp (map-set freelancer-profiles freelancer
                    (merge fp { disputes-won: (+ (get disputes-won fp) u1) }))
                true
            )
            true
        )

        (ok true)
    )
)

;; ============================================
;; Admin Functions
;; ============================================

;; Add an arbitrator
(define-public (add-arbitrator (arbitrator principal))
    (begin
        (asserts! (is-owner) ERR_UNAUTHORIZED)
        (ok (map-set arbitrators arbitrator true))
    )
)

;; Remove an arbitrator
(define-public (remove-arbitrator (arbitrator principal))
    (begin
        (asserts! (is-owner) ERR_UNAUTHORIZED)
        (ok (map-delete arbitrators arbitrator))
    )
)

;; ============================================
;; Read-Only Functions
;; ============================================

;; Get freelancer profile
(define-read-only (get-freelancer-profile (freelancer principal))
    (map-get? freelancer-profiles freelancer)
)

;; Get client profile
(define-read-only (get-client-profile (client principal))
    (map-get? client-profiles client)
)

;; Get job details
(define-read-only (get-job (job-id uint))
    (map-get? jobs job-id)
)

;; Get job rating
(define-read-only (get-job-rating (job-id uint))
    (map-get? job-ratings job-id)
)

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes dispute-id)
)

;; Get dispute ID for a job
(define-read-only (get-job-dispute-id (job-id uint))
    (map-get? job-disputes job-id)
)

;; Check if address is an arbitrator
(define-read-only (is-arbitrator-check (address principal))
    (default-to false (map-get? arbitrators address))
)

;; Get total number of jobs
(define-read-only (get-total-jobs)
    (var-get job-counter)
)

;; Get total number of disputes
(define-read-only (get-total-disputes)
    (var-get dispute-counter)
)

;; Calculate freelancer reputation score (0-100)
;; Weighted: 30% delivery, 35% quality, 35% satisfaction
(define-read-only (get-reputation-score (freelancer principal))
    (match (map-get? freelancer-profiles freelancer)
        profile
        (let (
            (delivery-component (/ (* (get avg-delivery-score profile) u30) u100))
            (quality-component (/ (* (get avg-quality-rating profile) u35) u500))
            (satisfaction-component (/ (* (get avg-satisfaction-rating profile) u35) u500))
        )
            (some (+ delivery-component (+ quality-component satisfaction-component)))
        )
        none
    )
)

;; Get contract STX balance (total escrow held)
(define-read-only (get-contract-balance)
    (stx-get-balance (as-contract tx-sender))
)
