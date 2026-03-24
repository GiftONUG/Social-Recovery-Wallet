;; GuardianVault - Social Recovery Wallet Protocol
;; Enables wallet recovery through trusted guardian networks with time-locked consensus

;; Constants
(define-constant VAULT_DEPLOYER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_AMOUNT (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_STATUS (err u104))
(define-constant ERR_INSUFFICIENT_STAKE (err u105))
(define-constant ERR_RECOVERY_EXPIRED (err u106))

;; Data Variables
(define-data-var min-guardian-bond uint u1000000)
(define-data-var recovery-window uint u1008)
(define-data-var guardian-reward-pct uint u10)

;; Data Maps
(define-map wallet-owners
  principal
  {
    trust-score: uint,
    recoveries-completed: uint,
    vault-balance: uint,
    successful-defenses: uint,
    failed-defenses: uint,
    active: bool
  }
)

(define-map guardian-networks
  principal
  {
    recoveries-assisted: uint,
    bonds-posted: uint,
    trust-score: uint,
    active: bool
  }
)

(define-map recovery-requests
  uint
  {
    vault-owner: principal,
    claimant: principal,
    locked-funds: uint,
    recovery-evidence: (string-ascii 500),
    status: (string-ascii 20),
    initiated-at: uint,
    resolved-at: (optional uint),
    challenged-at: (optional uint)
  }
)

(define-map recovery-attestations
  uint
  {
    owner-confidence: uint,
    claimant-confidence: uint,
    owner-statement: (string-ascii 500),
    claimant-statement: (string-ascii 500),
    attested-at: uint
  }
)

(define-map recovery-challenges
  uint
  {
    request-id: uint,
    objector: principal,
    objection-basis: (string-ascii 500),
    status: (string-ascii 20),
    filed-at: uint,
    expires-at: uint,
    guardian-panel: (list 5 principal),
    votes-for-owner: uint,
    votes-for-claimant: uint,
    resolved-for: (optional principal)
  }
)

(define-map guardian-commitments
  { challenge-id: uint, guardian: principal }
  { bonded-amount: uint, stance: (optional bool) }
)

(define-data-var next-request-id uint u1)
(define-data-var next-challenge-id uint u1)

;; Public Functions

(define-public (register-guardian-network)
  (let ((caller tx-sender))
    (asserts! (is-none (map-get? guardian-networks caller)) ERR_ALREADY_EXISTS)
    (ok (map-set guardian-networks caller {
      recoveries-assisted: u0,
      bonds-posted: u0,
      trust-score: u100,
      active: true
    }))
  )
)

(define-public (initiate-recovery-request (vault-owner principal) (locked-funds uint) (recovery-evidence (string-ascii 500)))
  (let (
    (request-id (var-get next-request-id))
    (caller tx-sender)
  )
    (asserts! (> locked-funds u0) ERR_INVALID_AMOUNT)
    (asserts! (> (len recovery-evidence) u0) ERR_INVALID_AMOUNT)
    (asserts! (is-some (map-get? guardian-networks caller)) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? wallet-owners vault-owner)) ERR_NOT_FOUND)

    (try! (stx-transfer? locked-funds caller (as-contract tx-sender)))

    (map-set recovery-requests request-id {
      vault-owner: vault-owner,
      claimant: caller,
      locked-funds: locked-funds,
      recovery-evidence: recovery-evidence,
      status: "pending",
      initiated-at: block-height,
      resolved-at: none,
      challenged-at: none
    })

    (match (map-get? guardian-networks caller)
      guardian-data (map-set guardian-networks caller (merge guardian-data {
        recoveries-assisted: (+ (get recoveries-assisted guardian-data) u1)
      }))
      false
    )

    (var-set next-request-id (+ request-id u1))
    (ok request-id)
  )
)

(define-public (acknowledge-recovery-request (request-id uint))
  (let (
    (caller tx-sender)
    (request-data (unwrap! (map-get? recovery-requests request-id) ERR_NOT_FOUND))
  )
    (asserts! (is-eq caller (get vault-owner request-data)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status request-data) "pending") ERR_INVALID_STATUS)

    (ok (map-set recovery-requests request-id (merge request-data {
      status: "active"
    })))
  )
)

(define-public (finalize-recovery (request-id uint))
  (let (
    (caller tx-sender)
    (request-data (unwrap! (map-get? recovery-requests request-id) ERR_NOT_FOUND))
    (vault-owner (get vault-owner request-data))
    (locked-funds (get locked-funds request-data))
  )
    (asserts! (is-eq caller (get claimant request-data)) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status request-data) "active") ERR_INVALID_STATUS)

    (try! (as-contract (stx-transfer? locked-funds tx-sender vault-owner)))

    (map-set recovery-requests request-id (merge request-data {
      status: "completed",
      resolved-at: (some block-height)
    }))

    (match (map-get? wallet-owners vault-owner)
      owner-data (map-set wallet-owners vault-owner (merge owner-data {
        recoveries-completed: (+ (get recoveries-completed owner-data) u1),
        vault-balance: (+ (get vault-balance owner-data) locked-funds),
        trust-score: (+ (get trust-score owner-data) u5)
      }))
      false
    )

    (match (map-get? guardian-networks caller)
      guardian-data (map-set guardian-networks caller (merge guardian-data {
        bonds-posted: (+ (get bonds-posted guardian-data) locked-funds)
      }))
      false
    )

    (ok true)
  )
)

(define-public (file-recovery-challenge (request-id uint) (objection-basis (string-ascii 500)))
  (let (
    (caller tx-sender)
    (request-data (unwrap! (map-get? recovery-requests request-id) ERR_NOT_FOUND))
    (challenge-id (var-get next-challenge-id))
  )
    (asserts! (or (is-eq caller (get vault-owner request-data))
                  (is-eq caller (get claimant request-data))) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status request-data) "active") ERR_INVALID_STATUS)
    (asserts! (> (len objection-basis) u0) ERR_INVALID_AMOUNT)

    (map-set recovery-requests request-id (merge request-data {
      status: "disputed",
      challenged-at: (some block-height)
    }))

    (map-set recovery-challenges challenge-id {
      request-id: request-id,
      objector: caller,
      objection-basis: objection-basis,
      status: "open",
      filed-at: block-height,
      expires-at: (+ block-height (var-get recovery-window)),
      guardian-panel: (list),
      votes-for-owner: u0,
      votes-for-claimant: u0,
      resolved-for: none
    })

    (var-set next-challenge-id (+ challenge-id u1))
    (ok challenge-id)
  )
)

(define-public (enlist-guardian (challenge-id uint))
  (let (
    (caller tx-sender)
    (challenge-data (unwrap! (map-get? recovery-challenges challenge-id) ERR_NOT_FOUND))
    (bond-required (var-get min-guardian-bond))
  )
    (asserts! (is-eq (get status challenge-data) "open") ERR_INVALID_STATUS)
    (asserts! (< (len (get guardian-panel challenge-data)) u5) ERR_INVALID_STATUS)

    (try! (stx-transfer? bond-required caller (as-contract tx-sender)))

    (map-set recovery-challenges challenge-id (merge challenge-data {
      guardian-panel: (unwrap! (as-max-len? (append (get guardian-panel challenge-data) caller) u5) ERR_INVALID_STATUS),
      status: (if (is-eq (+ (len (get guardian-panel challenge-data)) u1) u5) "voting" "open")
    }))

    (map-set guardian-commitments { challenge-id: challenge-id, guardian: caller } {
      bonded-amount: bond-required,
      stance: none
    })

    (ok true)
  )
)

(define-public (cast-guardian-stance (challenge-id uint) (back-owner bool))
  (let (
    (caller tx-sender)
    (challenge-data (unwrap! (map-get? recovery-challenges challenge-id) ERR_NOT_FOUND))
    (commitment-data (unwrap! (map-get? guardian-commitments { challenge-id: challenge-id, guardian: caller }) ERR_UNAUTHORIZED))
  )
    (asserts! (is-eq (get status challenge-data) "voting") ERR_INVALID_STATUS)
    (asserts! (< block-height (get expires-at challenge-data)) ERR_RECOVERY_EXPIRED)
    (asserts! (is-none (get stance commitment-data)) ERR_ALREADY_EXISTS)

    (map-set guardian-commitments { challenge-id: challenge-id, guardian: caller } (merge commitment-data {
      stance: (some back-owner)
    }))

    (if back-owner
      (map-set recovery-challenges challenge-id (merge challenge-data {
        votes-for-owner: (+ (get votes-for-owner challenge-data) u1)
      }))
      (map-set recovery-challenges challenge-id (merge challenge-data {
        votes-for-claimant: (+ (get votes-for-claimant challenge-data) u1)
      }))
    )

    (ok true)
  )
)

(define-read-only (get-wallet-owner (owner principal))
  (map-get? wallet-owners owner)
)

(define-read-only (get-guardian-network (guardian principal))
  (map-get? guardian-networks guardian)
)

(define-read-only (get-recovery-request (request-id uint))
  (map-get? recovery-requests request-id)
)

(define-read-only (get-recovery-attestation (request-id uint))
  (map-get? recovery-attestations request-id)
)

(define-read-only (get-recovery-challenge (challenge-id uint))
  (map-get? recovery-challenges challenge-id)
)

(define-read-only (get-next-request-id)
  (var-get next-request-id)
)

(define-read-only (get-next-challenge-id)
  (var-get next-challenge-id)
)