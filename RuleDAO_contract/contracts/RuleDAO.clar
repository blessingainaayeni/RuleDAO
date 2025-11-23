;; title: RuleDAO
;; version: 1.0.0
;; summary: Organizational policy voting platform with escrow mechanics
;; description: Enables transparent rule adoption and decision implementation through stakeholder participation

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u101))
(define-constant ERR-PROPOSAL-EXPIRED (err u102))
(define-constant ERR-PROPOSAL-NOT-ACTIVE (err u103))
(define-constant ERR-ALREADY-VOTED (err u104))
(define-constant ERR-INSUFFICIENT-ESCROW (err u105))
(define-constant ERR-PROPOSAL-NOT-PASSED (err u106))
(define-constant ERR-PROPOSAL-ALREADY-EXECUTED (err u107))
(define-constant ERR-INVALID-PROPOSAL (err u108))
(define-constant ERR-ESCROW-NOT-RELEASED (err u109))

;; Voting parameters
(define-constant VOTING-PERIOD u1440) ;; ~10 days in blocks (assuming 10 min blocks)
(define-constant QUORUM-PERCENTAGE u20) ;; 20% quorum required
(define-constant APPROVAL-THRESHOLD u51) ;; 51% approval required

;; data vars
(define-data-var proposal-count uint u0)
(define-data-var total-voting-power uint u0)

;; data maps
;; Stakeholder voting power
(define-map stakeholders principal uint)

;; Proposals structure
(define-map proposals
    uint
    {
        proposer: principal,
        title: (string-ascii 100),
        description: (string-utf8 500),
        rule-hash: (buff 32),
        escrow-amount: uint,
        votes-for: uint,
        votes-against: uint,
        start-block: uint,
        end-block: uint,
        executed: bool,
        passed: bool
    }
)

;; Track votes per proposal per voter
(define-map votes
    { proposal-id: uint, voter: principal }
    { vote: bool, weight: uint }
)

;; Escrow funds per proposal
(define-map proposal-escrow
    uint
    { amount: uint, released: bool }
)

;; public functions

;; Initialize or update stakeholder voting power
(define-public (set-voting-power (stakeholder principal) (power uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (let
            (
                (current-power (default-to u0 (map-get? stakeholders stakeholder)))
            )
            (map-set stakeholders stakeholder power)
            (var-set total-voting-power
                (+ (- (var-get total-voting-power) current-power) power))
            (ok true)
        )
    )
)

;; Create a new proposal
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-utf8 500))
    (rule-hash (buff 32))
    (escrow-amount uint))
    (let
        (
            (proposal-id (+ (var-get proposal-count) u1))
            (voter-power (default-to u0 (map-get? stakeholders tx-sender)))
        )
        ;; Ensure proposer has voting power
        (asserts! (> voter-power u0) ERR-NOT-AUTHORIZED)

        ;; Transfer escrow amount to contract
        (if (> escrow-amount u0)
            (try! (stx-transfer? escrow-amount tx-sender (as-contract tx-sender)))
            true
        )

        ;; Create proposal
        (map-set proposals proposal-id
            {
                proposer: tx-sender,
                title: title,
                description: description,
                rule-hash: rule-hash,
                escrow-amount: escrow-amount,
                votes-for: u0,
                votes-against: u0,
                start-block: stacks-block-height,
                end-block: (+ stacks-block-height VOTING-PERIOD),
                executed: false,
                passed: false
            }
        )

        ;; Set escrow tracking
        (map-set proposal-escrow proposal-id
            { amount: escrow-amount, released: false }
        )

        (var-set proposal-count proposal-id)
        (ok proposal-id)
    )
)

;; Vote on a proposal
(define-public (vote (proposal-id uint) (vote-for bool))
    (let
        (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (voter-power (default-to u0 (map-get? stakeholders tx-sender)))
            (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
        )
        ;; Validations
        (asserts! (> voter-power u0) ERR-NOT-AUTHORIZED)
        (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)
        (asserts! (<= stacks-block-height (get end-block proposal)) ERR-PROPOSAL-EXPIRED)

        ;; Record vote
        (map-set votes
            { proposal-id: proposal-id, voter: tx-sender }
            { vote: vote-for, weight: voter-power }
        )

        ;; Update proposal vote counts
        (if vote-for
            (map-set proposals proposal-id
                (merge proposal { votes-for: (+ (get votes-for proposal) voter-power) }))
            (map-set proposals proposal-id
                (merge proposal { votes-against: (+ (get votes-against proposal) voter-power) }))
        )

        (ok true)
    )
)

;; Finalize and execute a proposal
(define-public (execute-proposal (proposal-id uint))
    (let
        (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
            (total-power (var-get total-voting-power))
        )
        ;; Validations
        (asserts! (> stacks-block-height (get end-block proposal)) ERR-PROPOSAL-NOT-ACTIVE)
        (asserts! (not (get executed proposal)) ERR-PROPOSAL-ALREADY-EXECUTED)

        ;; Check quorum
        (asserts! (>= (* total-votes u100) (* total-power QUORUM-PERCENTAGE))
            ERR-PROPOSAL-NOT-PASSED)

        ;; Check approval threshold
        (let
            (
                (passed (>= (* (get votes-for proposal) u100)
                           (* total-votes APPROVAL-THRESHOLD)))
            )
            ;; Update proposal status
            (map-set proposals proposal-id
                (merge proposal { executed: true, passed: passed })
            )

            ;; If passed, release escrow to proposer
            ;; If failed, keep in contract (could be redistributed or burned)
            (if (and passed (> (get escrow-amount proposal) u0))
                (begin
                    (try! (as-contract (stx-transfer?
                        (get escrow-amount proposal)
                        tx-sender
                        (get proposer proposal))))
                    (map-set proposal-escrow proposal-id
                        { amount: (get escrow-amount proposal), released: true })
                )
                true
            )

            (ok passed)
        )
    )
)

;; Withdraw escrow if proposal failed (contract owner can redistribute)
(define-public (withdraw-failed-escrow (proposal-id uint) (recipient principal))
    (let
        (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (escrow (unwrap! (map-get? proposal-escrow proposal-id) ERR-PROPOSAL-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (asserts! (get executed proposal) ERR-PROPOSAL-NOT-ACTIVE)
        (asserts! (not (get passed proposal)) ERR-PROPOSAL-NOT-PASSED)
        (asserts! (not (get released escrow)) ERR-ESCROW-NOT-RELEASED)
        (asserts! (> (get amount escrow) u0) ERR-INSUFFICIENT-ESCROW)

        (try! (as-contract (stx-transfer? (get amount escrow) tx-sender recipient)))
        (map-set proposal-escrow proposal-id
            { amount: (get amount escrow), released: true })
        (ok true)
    )
)

;; read only functions

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get voter's vote on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
    (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get stakeholder voting power
(define-read-only (get-voting-power (stakeholder principal))
    (default-to u0 (map-get? stakeholders stakeholder))
)

;; Get total number of proposals
(define-read-only (get-proposal-count)
    (ok (var-get proposal-count))
)

;; Get total voting power in the system
(define-read-only (get-total-voting-power)
    (ok (var-get total-voting-power))
)

;; Check if proposal is active (can still vote)
(define-read-only (is-proposal-active (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal (ok (and
            (<= stacks-block-height (get end-block proposal))
            (not (get executed proposal))))
        ERR-PROPOSAL-NOT-FOUND
    )
)

;; Get proposal results
(define-read-only (get-proposal-results (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (let
                (
                    (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
                    (total-power (var-get total-voting-power))
                )
                (ok {
                    votes-for: (get votes-for proposal),
                    votes-against: (get votes-against proposal),
                    total-votes: total-votes,
                    quorum-met: (>= (* total-votes u100) (* total-power QUORUM-PERCENTAGE)),
                    approval-percentage: (if (> total-votes u0)
                        (/ (* (get votes-for proposal) u100) total-votes)
                        u0),
                    passed: (get passed proposal),
                    executed: (get executed proposal)
                })
            )
        ERR-PROPOSAL-NOT-FOUND
    )
)

;; Get escrow details for a proposal
(define-read-only (get-proposal-escrow (proposal-id uint))
    (map-get? proposal-escrow proposal-id)
)
