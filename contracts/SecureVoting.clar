(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_ELECTION_NOT_FOUND (err u1001))
(define-constant ERR_ELECTION_NOT_ACTIVE (err u1002))
(define-constant ERR_ALREADY_VOTED (err u1003))
(define-constant ERR_INVALID_CANDIDATE (err u1004))
(define-constant ERR_ELECTION_ONGOING (err u1005))
(define-constant ERR_INVALID_PARAMS (err u1006))
(define-constant ERR_VOTER_NOT_REGISTERED (err u1007))
(define-constant ERR_CANNOT_DELEGATE_TO_SELF (err u1008))
(define-constant ERR_SNAPSHOT_NOT_FOUND (err u1009))
(define-constant SNAPSHOT_INTERVAL u288)

(define-data-var election-counter uint u0)

(define-map elections uint {
    title: (string-ascii 100), description: (string-ascii 500), creator: principal,
    start-block: uint, end-block: uint, candidates: (list 10 (string-ascii 50)),
    total-votes: uint, is-finalized: bool
})

(define-map election-votes {election-id: uint, candidate: (string-ascii 50)} {vote-count: uint})
(define-map voter-records {election-id: uint, voter: principal} {candidate: (string-ascii 50), vote-block: uint})
(define-map registered-voters {election-id: uint, voter: principal} bool)
(define-map election-admins {election-id: uint, admin: principal} bool)
(define-map delegations {election-id: uint, voter: principal} {delegate: principal, expiry-block: uint})
(define-map election-snapshots {election-id: uint, snapshot-index: uint} {
    block-height: uint,
    total-votes: uint,
    candidate-votes: (list 10 uint)
})
(define-map election-snapshot-count {election-id: uint} uint)

(define-public (create-election (title (string-ascii 100)) (description (string-ascii 500)) 
    (duration-blocks uint) (candidates (list 10 (string-ascii 50))))
    (let ((election-id (+ (var-get election-counter) u1)) (end-block (+ stacks-block-height duration-blocks)))
        (asserts! (> (len candidates) u1) ERR_INVALID_PARAMS)
        (asserts! (> duration-blocks u0) ERR_INVALID_PARAMS)
        (map-set elections election-id {
            title: title, description: description, creator: tx-sender,
            start-block: stacks-block-height, end-block: end-block, candidates: candidates,
            total-votes: u0, is-finalized: false
        })
        (map-set election-admins {election-id: election-id, admin: tx-sender} true)
        (var-set election-counter election-id)
        (ok election-id)
    )
)

(define-public (register-voter (election-id uint) (voter principal))
    (let ((election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND)))
        (asserts! (is-election-admin election-id tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (< stacks-block-height (get end-block election)) ERR_ELECTION_NOT_ACTIVE)
        (map-set registered-voters {election-id: election-id, voter: voter} true)
        (ok true)
    )
)

(define-public (add-election-admin (election-id uint) (new-admin principal))
    (let ((election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get creator election)) ERR_NOT_AUTHORIZED)
        (map-set election-admins {election-id: election-id, admin: new-admin} true)
        (ok true)
    )
)

(define-public (delegate-vote (election-id uint) (delegate principal) (expiry-blocks uint))
    (let ((expiry-block (+ stacks-block-height expiry-blocks)))
        (asserts! (is-voter-registered election-id tx-sender) ERR_VOTER_NOT_REGISTERED)
        (asserts! (is-voter-registered election-id delegate) ERR_VOTER_NOT_REGISTERED)
        (asserts! (not (is-eq tx-sender delegate)) ERR_CANNOT_DELEGATE_TO_SELF)
        (asserts! (> expiry-blocks u0) ERR_INVALID_PARAMS)
        (asserts! (is-none (map-get? voter-records {election-id: election-id, voter: tx-sender})) ERR_ALREADY_VOTED)
        (map-set delegations {election-id: election-id, voter: tx-sender} {delegate: delegate, expiry-block: expiry-block})
        (ok true)
    )
)

(define-public (revoke-delegation (election-id uint))
    (begin
        (asserts! (is-some (map-get? delegations {election-id: election-id, voter: tx-sender})) ERR_INVALID_PARAMS)
        (map-delete delegations {election-id: election-id, voter: tx-sender})
        (ok true)
    )
)

(define-public (cast-vote (election-id uint) (candidate (string-ascii 50)))
    (let (
        (election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND))
        (vote-weight (get-voting-power election-id tx-sender))
        (current-votes (default-to u0 (get vote-count (map-get? election-votes {election-id: election-id, candidate: candidate}))))
    )
        (asserts! (is-voter-registered election-id tx-sender) ERR_VOTER_NOT_REGISTERED)
        (asserts! (>= stacks-block-height (get start-block election)) ERR_ELECTION_NOT_ACTIVE)
        (asserts! (< stacks-block-height (get end-block election)) ERR_ELECTION_NOT_ACTIVE)
        (asserts! (is-none (map-get? voter-records {election-id: election-id, voter: tx-sender})) ERR_ALREADY_VOTED)
        (asserts! (is-some (index-of (get candidates election) candidate)) ERR_INVALID_CANDIDATE)
        (map-set election-votes {election-id: election-id, candidate: candidate} {vote-count: (+ current-votes vote-weight)})
        (map-set voter-records {election-id: election-id, voter: tx-sender} {candidate: candidate, vote-block: stacks-block-height})
        (map-set elections election-id (merge election {total-votes: (+ (get total-votes election) vote-weight)}))
        (if (should-create-snapshot election-id) (create-ballot-snapshot election-id) false)
        (ok vote-weight)
    )
)

(define-public (finalize-election (election-id uint))
    (let ((election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND)))
        (asserts! (is-election-admin election-id tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (>= stacks-block-height (get end-block election)) ERR_ELECTION_ONGOING)
        (asserts! (not (get is-finalized election)) ERR_ELECTION_NOT_ACTIVE)
        (map-set elections election-id (merge election {is-finalized: true}))
        (ok true)
    )
)

(define-public (extend-election (election-id uint) (additional-blocks uint))
    (let ((election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get creator election)) ERR_NOT_AUTHORIZED)
        (asserts! (< stacks-block-height (get end-block election)) ERR_ELECTION_NOT_ACTIVE)
        (asserts! (> additional-blocks u0) ERR_INVALID_PARAMS)
        (map-set elections election-id (merge election {end-block: (+ (get end-block election) additional-blocks)}))
        (ok (+ (get end-block election) additional-blocks))
    )
)

(define-read-only (get-voting-power (election-id uint) (voter principal))
    (+ u1 (count-delegated-votes election-id voter))
)

(define-read-only (count-delegated-votes (election-id uint) (delegate principal))
    (get count (fold check-delegation (list tx-sender contract-caller delegate) {delegate: delegate, election-id: election-id, count: u0}))
)

(define-private (check-delegation (voter principal) (context {delegate: principal, election-id: uint, count: uint}))
    (match (map-get? delegations {election-id: (get election-id context), voter: voter})
        delegation (if (and (is-eq (get delegate delegation) (get delegate context))
                           (> (get expiry-block delegation) stacks-block-height)
                           (is-none (map-get? voter-records {election-id: (get election-id context), voter: voter})))
                      (merge context {count: (+ (get count context) u1)}) context) context)
)

(define-read-only (get-delegation (election-id uint) (voter principal))
    (let ((delegation (map-get? delegations {election-id: election-id, voter: voter})))
        (match delegation del (if (> (get expiry-block del) stacks-block-height) (some del) none) none)
    )
)

(define-read-only (has-active-delegation (election-id uint) (voter principal))
    (is-some (get-delegation election-id voter))
)

(define-read-only (get-election (election-id uint))
    (map-get? elections election-id)
)

(define-read-only (get-election-results (election-id uint))
    (let ((election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND)))
        (asserts! (get is-finalized election) ERR_ELECTION_ONGOING)
        (ok {election: election, results: (map get-candidate-votes (get candidates election))})
    )
)

(define-read-only (get-candidate-votes (candidate (string-ascii 50)))
    (get vote-count (default-to {vote-count: u0} (map-get? election-votes {election-id: u1, candidate: candidate})))
)

(define-read-only (get-voter-record (election-id uint) (voter principal))
    (map-get? voter-records {election-id: election-id, voter: voter})
)

(define-read-only (has-voted (election-id uint) (voter principal))
    (is-some (map-get? voter-records {election-id: election-id, voter: voter}))
)

(define-read-only (is-voter-registered (election-id uint) (voter principal))
    (default-to false (map-get? registered-voters {election-id: election-id, voter: voter}))
)

(define-read-only (is-election-active (election-id uint))
    (match (map-get? elections election-id)
        election (and (>= stacks-block-height (get start-block election)) (< stacks-block-height (get end-block election)) (not (get is-finalized election))) false)
)

(define-read-only (is-election-admin (election-id uint) (user principal))
    (default-to false (map-get? election-admins {election-id: election-id, admin: user}))
)

(define-read-only (get-total-elections)
    (var-get election-counter)
)

(define-read-only (get-current-block)
    stacks-block-height
)

(define-read-only (get-contract-info)
    (ok {total-elections: (var-get election-counter), current-block: stacks-block-height})
)

(define-private (should-create-snapshot (election-id uint))
    (let ((election (unwrap! (map-get? elections election-id) false))
          (last-snapshot (default-to u0 (map-get? election-snapshot-count {election-id: election-id})))
          (snapshot-block (+ (get start-block election) (* last-snapshot SNAPSHOT_INTERVAL))))
        (and (>= stacks-block-height (+ snapshot-block SNAPSHOT_INTERVAL)) (< stacks-block-height (get end-block election)))
    )
)

(define-private (create-ballot-snapshot (election-id uint))
    (let (
        (election (unwrap! (map-get? elections election-id) false))
        (current-count (default-to u0 (map-get? election-snapshot-count {election-id: election-id})))
        (new-index (+ current-count u1))
        (candidates (get candidates election))
        (votes-list (map get-snapshot-vote-count candidates))
    )
        (map-set election-snapshots {election-id: election-id, snapshot-index: new-index} {
            block-height: stacks-block-height,
            total-votes: (get total-votes election),
            candidate-votes: votes-list
        })
        (map-set election-snapshot-count {election-id: election-id} new-index)
        true
    )
)

(define-private (get-snapshot-vote-count (candidate (string-ascii 50)))
    (default-to u0 (get vote-count (map-get? election-votes {election-id: u1, candidate: candidate})))
)

(define-read-only (get-ballot-snapshot (election-id uint) (snapshot-index uint))
    (let ((snapshot (map-get? election-snapshots {election-id: election-id, snapshot-index: snapshot-index})))
        (match snapshot snap (ok snap) (err ERR_SNAPSHOT_NOT_FOUND))
    )
)

(define-read-only (get-snapshot-count (election-id uint))
    (default-to u0 (map-get? election-snapshot-count {election-id: election-id}))
)

(define-read-only (get-all-snapshots (election-id uint))
    (let ((count (get-snapshot-count election-id)))
        (ok {snapshot-count: count, election-id: election-id})
    )
)
