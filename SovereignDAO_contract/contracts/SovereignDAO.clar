;; title: SovereignDAO
;; version: 1.0.0
;; summary: Full-stack DAO governance for protocol upgrades, treasury ops, and contributor mandates
;; description: A decentralized autonomous organization contract that enables token-weighted
;;   governance over protocol upgrades, treasury management, and contributor mandate assignments.

;; =====================
;; CONSTANTS
;; =====================

;; Deployer / admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u1000))
(define-constant ERR_ALREADY_MEMBER (err u1001))
(define-constant ERR_NOT_MEMBER (err u1002))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u1003))
(define-constant ERR_ALREADY_VOTED (err u1004))
(define-constant ERR_VOTING_CLOSED (err u1005))
(define-constant ERR_VOTING_STILL_OPEN (err u1006))
(define-constant ERR_PROPOSAL_NOT_PASSED (err u1007))
(define-constant ERR_ALREADY_EXECUTED (err u1008))
(define-constant ERR_INSUFFICIENT_FUNDS (err u1009))
(define-constant ERR_INVALID_AMOUNT (err u1010))
(define-constant ERR_MANDATE_NOT_FOUND (err u1011))
(define-constant ERR_MANDATE_ALREADY_COMPLETED (err u1012))
(define-constant ERR_INVALID_INPUT (err u1013))

;; Proposal types
(define-constant PROPOSAL_TYPE_UPGRADE u1)
(define-constant PROPOSAL_TYPE_TREASURY u2)
(define-constant PROPOSAL_TYPE_MANDATE u3)

;; Governance parameters
(define-constant VOTING_PERIOD u144) ;; ~1 day in blocks
(define-constant QUORUM_PERCENT u20) ;; 20% of total voting power
(define-constant PASS_THRESHOLD u51) ;; 51% to pass

;; =====================
;; DATA VARIABLES
;; =====================

(define-data-var proposal-count uint u0)
(define-data-var mandate-count uint u0)
(define-data-var total-members uint u0)
(define-data-var total-voting-power uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var dao-name (string-ascii 50) "SovereignDAO")
(define-data-var dao-active bool true)

;; =====================
;; DATA MAPS
;; =====================

;; Members registry: principal -> member info
(define-map members
  principal
  {
    voting-power: uint,
    joined-at: uint,
    is-active: bool
  }
)

;; Proposals
(define-map proposals
  uint
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    passed: bool,
    treasury-amount: uint,
    treasury-recipient: (optional principal),
    mandate-contributor: (optional principal),
    mandate-description: (string-ascii 200)
  }
)

;; Vote tracking: {proposal-id, voter} -> vote
(define-map votes
  { proposal-id: uint, voter: principal }
  { in-favor: bool, power: uint }
)

;; Contributor mandates
(define-map mandates
  uint
  {
    contributor: principal,
    description: (string-ascii 200),
    proposal-id: uint,
    created-at: uint,
    completed: bool,
    reward-amount: uint
  }
)

;; =====================
;; PRIVATE FUNCTIONS
;; =====================

(define-private (is-member (who principal))
  (match (map-get? members who)
    member (get is-active member)
    false
  )
)

(define-private (is-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-voting-open (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal (and
      (< stacks-block-height (get end-block proposal))
      (>= stacks-block-height (get start-block proposal))
      (not (get executed proposal))
    )
    false
  )
)

(define-private (has-quorum (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (let (
        (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
        (required-quorum (/ (* (var-get total-voting-power) QUORUM_PERCENT) u100))
      )
        (>= total-votes required-quorum)
      )
    false
  )
)

(define-private (has-passed (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (let (
        (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
      )
        (if (is-eq total-votes u0)
          false
          (>= (/ (* (get votes-for proposal) u100) total-votes) PASS_THRESHOLD)
        )
      )
    false
  )
)

;; =====================
;; PUBLIC FUNCTIONS
;; =====================

;; --- Membership ---

;; Add a member (owner-only)
(define-public (add-member (who principal) (voting-power uint))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (> voting-power u0) ERR_INVALID_INPUT)
    (asserts! (not (is-member who)) ERR_ALREADY_MEMBER)
    (map-set members who {
      voting-power: voting-power,
      joined-at: stacks-block-height,
      is-active: true
    })
    (var-set total-members (+ (var-get total-members) u1))
    (var-set total-voting-power (+ (var-get total-voting-power) voting-power))
    (ok true)
  )
)

;; Remove a member (owner-only)
(define-public (remove-member (who principal))
  (let (
    (member (unwrap! (map-get? members who) ERR_NOT_MEMBER))
  )
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (get is-active member) ERR_NOT_MEMBER)
    (map-set members who (merge member { is-active: false }))
    (var-set total-members (- (var-get total-members) u1))
    (var-set total-voting-power (- (var-get total-voting-power) (get voting-power member)))
    (ok true)
  )
)

;; --- Treasury ---

;; Deposit STX into the DAO treasury
(define-public (deposit (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok amount)
  )
)

;; --- Proposals ---

;; Create a protocol upgrade proposal
(define-public (propose-upgrade (title (string-ascii 100)) (description (string-ascii 500)))
  (let (
    (proposal-id (+ (var-get proposal-count) u1))
  )
    (asserts! (is-member tx-sender) ERR_NOT_MEMBER)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (map-set proposals proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      proposal-type: PROPOSAL_TYPE_UPGRADE,
      votes-for: u0,
      votes-against: u0,
      start-block: stacks-block-height,
      end-block: (+ stacks-block-height VOTING_PERIOD),
      executed: false,
      passed: false,
      treasury-amount: u0,
      treasury-recipient: none,
      mandate-contributor: none,
      mandate-description: ""
    })
    (var-set proposal-count proposal-id)
    (ok proposal-id)
  )
)

;; Create a treasury spend proposal
(define-public (propose-treasury-spend
    (title (string-ascii 100))
    (description (string-ascii 500))
    (amount uint)
    (recipient principal)
  )
  (let (
    (proposal-id (+ (var-get proposal-count) u1))
  )
    (asserts! (is-member tx-sender) ERR_NOT_MEMBER)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (<= amount (var-get treasury-balance)) ERR_INSUFFICIENT_FUNDS)
    (map-set proposals proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      proposal-type: PROPOSAL_TYPE_TREASURY,
      votes-for: u0,
      votes-against: u0,
      start-block: stacks-block-height,
      end-block: (+ stacks-block-height VOTING_PERIOD),
      executed: false,
      passed: false,
      treasury-amount: amount,
      treasury-recipient: (some recipient),
      mandate-contributor: none,
      mandate-description: ""
    })
    (var-set proposal-count proposal-id)
    (ok proposal-id)
  )
)

;; Create a contributor mandate proposal
(define-public (propose-mandate
    (title (string-ascii 100))
    (description (string-ascii 500))
    (contributor principal)
    (mandate-desc (string-ascii 200))
    (reward uint)
  )
  (let (
    (proposal-id (+ (var-get proposal-count) u1))
  )
    (asserts! (is-member tx-sender) ERR_NOT_MEMBER)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    (asserts! (> (len mandate-desc) u0) ERR_INVALID_INPUT)
    (map-set proposals proposal-id {
      proposer: tx-sender,
      title: title,
      description: description,
      proposal-type: PROPOSAL_TYPE_MANDATE,
      votes-for: u0,
      votes-against: u0,
      start-block: stacks-block-height,
      end-block: (+ stacks-block-height VOTING_PERIOD),
      executed: false,
      passed: false,
      treasury-amount: reward,
      treasury-recipient: none,
      mandate-contributor: (some contributor),
      mandate-description: mandate-desc
    })
    (var-set proposal-count proposal-id)
    (ok proposal-id)
  )
)

;; --- Voting ---

;; Cast a vote on a proposal
(define-public (vote (proposal-id uint) (in-favor bool))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    (member (unwrap! (map-get? members tx-sender) ERR_NOT_MEMBER))
    (voter-power (get voting-power member))
  )
    (asserts! (get is-active member) ERR_NOT_MEMBER)
    (asserts! (is-voting-open proposal-id) ERR_VOTING_CLOSED)
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    ;; Record the vote
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { in-favor: in-favor, power: voter-power }
    )
    ;; Update proposal tallies
    (if in-favor
      (map-set proposals proposal-id
        (merge proposal { votes-for: (+ (get votes-for proposal) voter-power) })
      )
      (map-set proposals proposal-id
        (merge proposal { votes-against: (+ (get votes-against proposal) voter-power) })
      )
    )
    (ok true)
  )
)

;; --- Execution ---

;; Execute a passed proposal after voting ends
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
  )
    (asserts! (>= stacks-block-height (get end-block proposal)) ERR_VOTING_STILL_OPEN)
    (asserts! (not (get executed proposal)) ERR_ALREADY_EXECUTED)
    (asserts! (has-quorum proposal-id) ERR_PROPOSAL_NOT_PASSED)
    (asserts! (has-passed proposal-id) ERR_PROPOSAL_NOT_PASSED)
    ;; Mark as executed and passed
    (map-set proposals proposal-id
      (merge proposal { executed: true, passed: true })
    )
    ;; Execute based on proposal type
    (if (is-eq (get proposal-type proposal) PROPOSAL_TYPE_TREASURY)
      (execute-treasury-spend proposal-id proposal)
      (if (is-eq (get proposal-type proposal) PROPOSAL_TYPE_MANDATE)
        (execute-mandate proposal-id proposal)
        (ok true) ;; Upgrade proposals are signaling only
      )
    )
  )
)

;; Internal: execute treasury spend
(define-private (execute-treasury-spend (proposal-id uint) (proposal {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    passed: bool,
    treasury-amount: uint,
    treasury-recipient: (optional principal),
    mandate-contributor: (optional principal),
    mandate-description: (string-ascii 200)
  }))
  (let (
    (amount (get treasury-amount proposal))
    (recipient (unwrap! (get treasury-recipient proposal) ERR_INVALID_INPUT))
  )
    (asserts! (<= amount (var-get treasury-balance)) ERR_INSUFFICIENT_FUNDS)
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (ok true)
  )
)

;; Internal: execute mandate creation
(define-private (execute-mandate (proposal-id uint) (proposal {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    proposal-type: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    passed: bool,
    treasury-amount: uint,
    treasury-recipient: (optional principal),
    mandate-contributor: (optional principal),
    mandate-description: (string-ascii 200)
  }))
  (let (
    (mandate-id (+ (var-get mandate-count) u1))
    (contributor (unwrap! (get mandate-contributor proposal) ERR_INVALID_INPUT))
  )
    (map-set mandates mandate-id {
      contributor: contributor,
      description: (get mandate-description proposal),
      proposal-id: proposal-id,
      created-at: stacks-block-height,
      completed: false,
      reward-amount: (get treasury-amount proposal)
    })
    (var-set mandate-count mandate-id)
    (ok true)
  )
)

;; Complete a mandate and pay the contributor (owner-only confirmation)
(define-public (complete-mandate (mandate-id uint))
  (let (
    (mandate (unwrap! (map-get? mandates mandate-id) ERR_MANDATE_NOT_FOUND))
    (reward (get reward-amount mandate))
    (contributor (get contributor mandate))
  )
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (asserts! (not (get completed mandate)) ERR_MANDATE_ALREADY_COMPLETED)
    ;; Pay reward if any
    (if (> reward u0)
      (begin
        (asserts! (<= reward (var-get treasury-balance)) ERR_INSUFFICIENT_FUNDS)
        (try! (as-contract (stx-transfer? reward tx-sender contributor)))
        (var-set treasury-balance (- (var-get treasury-balance) reward))
        true
      )
      true
    )
    ;; Mark as completed
    (map-set mandates mandate-id (merge mandate { completed: true }))
    (ok true)
  )
)

;; --- Admin ---

;; Toggle DAO active state
(define-public (set-dao-active (active bool))
  (begin
    (asserts! (is-owner) ERR_UNAUTHORIZED)
    (var-set dao-active active)
    (ok true)
  )
)

;; =====================
;; READ-ONLY FUNCTIONS
;; =====================

(define-read-only (get-dao-info)
  {
    name: (var-get dao-name),
    active: (var-get dao-active),
    total-members: (var-get total-members),
    total-voting-power: (var-get total-voting-power),
    treasury-balance: (var-get treasury-balance),
    proposal-count: (var-get proposal-count),
    mandate-count: (var-get mandate-count)
  }
)

(define-read-only (get-member (who principal))
  (map-get? members who)
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-mandate (mandate-id uint))
  (map-get? mandates mandate-id)
)

(define-read-only (get-treasury-balance)
  (var-get treasury-balance)
)

(define-read-only (is-dao-member (who principal))
  (is-member who)
)

(define-read-only (is-proposal-voting-open (proposal-id uint))
  (is-voting-open proposal-id)
)

(define-read-only (has-proposal-passed (proposal-id uint))
  (and (has-quorum proposal-id) (has-passed proposal-id))
)
