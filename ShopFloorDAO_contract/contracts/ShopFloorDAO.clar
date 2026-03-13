;; title: ShopFloorDAO
;; version: 1.0.0
;; summary: Workplace democracy through secure contract-ratification votes and labor-relations ballots
;; description: ShopFloorDAO enables workers to propose, discuss, and ratify
;;   collective-bargaining agreements and labor-relations measures via
;;   on-chain voting with transparent tallies and tamper-proof results.

;; =====================================================================
;; Constants
;; =====================================================================

;; Contract deployer is the initial admin
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_ALREADY_MEMBER (err u1001))
(define-constant ERR_NOT_MEMBER (err u1002))
(define-constant ERR_BALLOT_NOT_FOUND (err u1003))
(define-constant ERR_BALLOT_NOT_ACTIVE (err u1004))
(define-constant ERR_ALREADY_VOTED (err u1005))
(define-constant ERR_BALLOT_STILL_ACTIVE (err u1006))
(define-constant ERR_INVALID_PARAMS (err u1007))
(define-constant ERR_BALLOT_EXPIRED (err u1008))
(define-constant ERR_ALREADY_FINALIZED (err u1009))
(define-constant ERR_NOT_ADMIN (err u1010))
(define-constant ERR_CANNOT_REMOVE_OWNER (err u1011))

;; Ballot type constants
(define-constant BALLOT_TYPE_CONTRACT_RATIFICATION u1)
(define-constant BALLOT_TYPE_LABOR_RELATIONS u2)

;; Ballot status constants
(define-constant STATUS_ACTIVE u1)
(define-constant STATUS_PASSED u2)
(define-constant STATUS_REJECTED u3)

;; =====================================================================
;; Data Variables
;; =====================================================================

;; Auto-incrementing ballot ID counter
(define-data-var ballot-id-nonce uint u0)

;; Total registered union members
(define-data-var total-members uint u0)

;; Quorum percentage required for a valid vote (e.g. u50 = 50%)
(define-data-var quorum-threshold uint u50)

;; Approval percentage required to pass (e.g. u51 = simple majority)
(define-data-var approval-threshold uint u51)

;; =====================================================================
;; Data Maps
;; =====================================================================

;; Registered union members / eligible voters
(define-map members
  principal
  {
    registered-at: uint,
    is-active: bool
  }
)

;; Admin / steward roster (can create ballots, add members)
(define-map admins principal bool)

;; Ballot definitions
(define-map ballots
  uint ;; ballot-id
  {
    creator: principal,
    title: (string-ascii 80),
    description: (string-ascii 256),
    ballot-type: uint,             ;; 1 = contract ratification, 2 = labor relations
    status: uint,                  ;; 1 = active, 2 = passed, 3 = rejected
    votes-for: uint,
    votes-against: uint,
    votes-abstain: uint,
    created-at: uint,
    expires-at: uint               ;; block height at which voting closes
  }
)

;; Track individual votes (one vote per member per ballot)
(define-map votes
  { ballot-id: uint, voter: principal }
  { choice: uint }  ;; 1 = for, 2 = against, 3 = abstain
)

;; =====================================================================
;; Private Functions
;; =====================================================================

;; Check whether the caller is an admin or the contract owner
(define-private (is-admin-or-owner (caller principal))
  (or (is-eq caller CONTRACT_OWNER)
      (default-to false (map-get? admins caller)))
)

;; Check whether a principal is a registered, active member
(define-private (is-active-member (who principal))
  (match (map-get? members who)
    member (get is-active member)
    false
  )
)

;; =====================================================================
;; Public Functions - Admin
;; =====================================================================

;; Add a new admin / union steward
(define-public (add-admin (new-admin principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (ok (map-set admins new-admin true))
  )
)

;; Remove an admin (cannot remove contract owner)
(define-public (remove-admin (target principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (not (is-eq target CONTRACT_OWNER)) ERR_CANNOT_REMOVE_OWNER)
    (ok (map-set admins target false))
  )
)

;; Register a new union member as an eligible voter
(define-public (register-member (member principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-none (map-get? members member)) ERR_ALREADY_MEMBER)
    (map-set members member {
      registered-at: stacks-block-height,
      is-active: true
    })
    (var-set total-members (+ (var-get total-members) u1))
    (ok true)
  )
)

;; Deactivate a member (e.g. leaves the union)
(define-public (deactivate-member (member principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-active-member member) ERR_NOT_MEMBER)
    (map-set members member
      (merge (unwrap-panic (map-get? members member)) { is-active: false })
    )
    (var-set total-members (- (var-get total-members) u1))
    (ok true)
  )
)

;; Reactivate a previously deactivated member
(define-public (reactivate-member (member principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (match (map-get? members member)
      entry (begin
        (asserts! (not (get is-active entry)) ERR_ALREADY_MEMBER)
        (map-set members member (merge entry { is-active: true }))
        (var-set total-members (+ (var-get total-members) u1))
        (ok true)
      )
      ERR_NOT_MEMBER
    )
  )
)

;; Update governance thresholds (owner only)
(define-public (set-thresholds (new-quorum uint) (new-approval uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (and (<= new-quorum u100) (<= new-approval u100)
                   (> new-quorum u0) (> new-approval u0))
              ERR_INVALID_PARAMS)
    (var-set quorum-threshold new-quorum)
    (var-set approval-threshold new-approval)
    (ok true)
  )
)

;; =====================================================================
;; Public Functions - Ballot Lifecycle
;; =====================================================================

;; Create a new ballot (admins or owner only)
(define-public (create-ballot
    (title (string-ascii 80))
    (description (string-ascii 256))
    (ballot-type uint)
    (duration uint))  ;; number of blocks the vote stays open
  (let
    (
      (new-id (+ (var-get ballot-id-nonce) u1))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (or (is-eq ballot-type BALLOT_TYPE_CONTRACT_RATIFICATION)
                  (is-eq ballot-type BALLOT_TYPE_LABOR_RELATIONS))
              ERR_INVALID_PARAMS)
    (asserts! (> duration u0) ERR_INVALID_PARAMS)

    (map-set ballots new-id {
      creator: tx-sender,
      title: title,
      description: description,
      ballot-type: ballot-type,
      status: STATUS_ACTIVE,
      votes-for: u0,
      votes-against: u0,
      votes-abstain: u0,
      created-at: stacks-block-height,
      expires-at: (+ stacks-block-height duration)
    })

    (var-set ballot-id-nonce new-id)
    (ok new-id)
  )
)

;; Cast a vote on an active ballot (members only)
;; choice: 1 = for, 2 = against, 3 = abstain
(define-public (cast-vote (ballot-id uint) (choice uint))
  (let
    (
      (ballot (unwrap! (map-get? ballots ballot-id) ERR_BALLOT_NOT_FOUND))
    )
    ;; Validate voter
    (asserts! (is-active-member tx-sender) ERR_NOT_MEMBER)
    ;; Validate ballot is active
    (asserts! (is-eq (get status ballot) STATUS_ACTIVE) ERR_BALLOT_NOT_ACTIVE)
    ;; Validate ballot has not expired
    (asserts! (<= stacks-block-height (get expires-at ballot)) ERR_BALLOT_EXPIRED)
    ;; Validate voter has not already voted
    (asserts! (is-none (map-get? votes { ballot-id: ballot-id, voter: tx-sender }))
              ERR_ALREADY_VOTED)
    ;; Validate choice
    (asserts! (and (>= choice u1) (<= choice u3)) ERR_INVALID_PARAMS)

    ;; Record the vote
    (map-set votes { ballot-id: ballot-id, voter: tx-sender } { choice: choice })

    ;; Update ballot tallies
    (map-set ballots ballot-id
      (merge ballot {
        votes-for: (if (is-eq choice u1)
                     (+ (get votes-for ballot) u1)
                     (get votes-for ballot)),
        votes-against: (if (is-eq choice u2)
                         (+ (get votes-against ballot) u1)
                         (get votes-against ballot)),
        votes-abstain: (if (is-eq choice u3)
                         (+ (get votes-abstain ballot) u1)
                         (get votes-abstain ballot))
      })
    )
    (ok true)
  )
)

;; Finalize a ballot after its voting window closes
(define-public (finalize-ballot (ballot-id uint))
  (let
    (
      (ballot (unwrap! (map-get? ballots ballot-id) ERR_BALLOT_NOT_FOUND))
      (total-votes (+ (get votes-for ballot)
                      (+ (get votes-against ballot) (get votes-abstain ballot))))
      (current-members (var-get total-members))
      (quorum-met (if (is-eq current-members u0)
                    false
                    (>= (* total-votes u100) (* current-members (var-get quorum-threshold)))))
      (decisive-votes (+ (get votes-for ballot) (get votes-against ballot)))
      (passed (if (is-eq decisive-votes u0)
                false
                (and quorum-met
                     (>= (* (get votes-for ballot) u100)
                          (* decisive-votes (var-get approval-threshold))))))
    )
    ;; Must still be active
    (asserts! (is-eq (get status ballot) STATUS_ACTIVE) ERR_ALREADY_FINALIZED)
    ;; Voting window must have ended
    (asserts! (> stacks-block-height (get expires-at ballot)) ERR_BALLOT_STILL_ACTIVE)

    ;; Set final status
    (map-set ballots ballot-id
      (merge ballot {
        status: (if passed STATUS_PASSED STATUS_REJECTED)
      })
    )
    (ok passed)
  )
)

;; =====================================================================
;; Read-Only Functions
;; =====================================================================

;; Get ballot details
(define-read-only (get-ballot (ballot-id uint))
  (map-get? ballots ballot-id)
)

;; Get the current ballot counter
(define-read-only (get-ballot-count)
  (var-get ballot-id-nonce)
)

;; Check if a principal is a registered active member
(define-read-only (is-member (who principal))
  (is-active-member who)
)

;; Get member details
(define-read-only (get-member-info (who principal))
  (map-get? members who)
)

;; Check if a principal is an admin
(define-read-only (is-admin (who principal))
  (is-admin-or-owner who)
)

;; Get a voter's choice on a specific ballot
(define-read-only (get-vote (ballot-id uint) (voter principal))
  (map-get? votes { ballot-id: ballot-id, voter: voter })
)

;; Check whether a member has voted on a ballot
(define-read-only (has-voted (ballot-id uint) (voter principal))
  (is-some (map-get? votes { ballot-id: ballot-id, voter: voter }))
)

;; Get current governance thresholds
(define-read-only (get-thresholds)
  {
    quorum: (var-get quorum-threshold),
    approval: (var-get approval-threshold)
  }
)

;; Get total registered (active) members
(define-read-only (get-total-members)
  (var-get total-members)
)

;; Get vote tallies for a ballot
(define-read-only (get-ballot-results (ballot-id uint))
  (match (map-get? ballots ballot-id)
    ballot (ok {
      votes-for: (get votes-for ballot),
      votes-against: (get votes-against ballot),
      votes-abstain: (get votes-abstain ballot),
      status: (get status ballot),
      total-votes: (+ (get votes-for ballot)
                      (+ (get votes-against ballot) (get votes-abstain ballot)))
    })
    ERR_BALLOT_NOT_FOUND
  )
)
