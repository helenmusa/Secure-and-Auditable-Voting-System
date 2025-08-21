(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_ELECTION_NOT_FOUND (err u1001))
(define-constant ERR_ELECTION_NOT_ACTIVE (err u1002))
(define-constant ERR_ALREADY_VOTED (err u1003))
(define-constant ERR_INVALID_CANDIDATE (err u1004))
(define-constant ERR_ELECTION_ONGOING (err u1005))
(define-constant ERR_INVALID_PARAMS (err u1006))
(define-constant ERR_VOTER_NOT_REGISTERED (err u1007))

(define-data-var election-counter uint u0)
(define-data-var contract-owner principal tx-sender)

(define-map elections
    uint
    {
        title: (string-ascii 100),
        description: (string-ascii 500),
        creator: principal,
        start-block: uint,
        end-block: uint,
        candidates: (list 10 (string-ascii 50)),
        total-votes: uint,
        is-finalized: bool
    }
)

(define-map election-votes
    {election-id: uint, candidate: (string-ascii 50)}
    {vote-count: uint}
)

(define-map voter-records
    {election-id: uint, voter: principal}
    {candidate: (string-ascii 50), vote-block: uint}
)

(define-map registered-voters
    {election-id: uint, voter: principal}
    bool
)

(define-map election-admins
    {election-id: uint, admin: principal}
    bool
)

(define-public (create-election 
    (title (string-ascii 100))
    (description (string-ascii 500))
    (duration-blocks uint)
    (candidates (list 10 (string-ascii 50))))
    (let (
        (election-id (+ (var-get election-counter) u1))
        (current-block stacks-block-height)
        (end-block (+ current-block duration-blocks))
    )
    (asserts! (> (len candidates) u1) ERR_INVALID_PARAMS)
    (asserts! (> duration-blocks u0) ERR_INVALID_PARAMS)
    (asserts! (<= (len candidates) u10) ERR_INVALID_PARAMS)
    
    (map-set elections election-id {
        title: title,
        description: description,
        creator: tx-sender,
        start-block: current-block,
        end-block: end-block,
        candidates: candidates,
        total-votes: u0,
        is-finalized: false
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

(define-public (cast-vote (election-id uint) (candidate (string-ascii 50)))
    (let (
        (election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND))
        (current-block stacks-block-height)
        (existing-vote (map-get? voter-records {election-id: election-id, voter: tx-sender}))
    )
    (asserts! (is-voter-registered election-id tx-sender) ERR_VOTER_NOT_REGISTERED)
    (asserts! (>= current-block (get start-block election)) ERR_ELECTION_NOT_ACTIVE)
    (asserts! (< current-block (get end-block election)) ERR_ELECTION_NOT_ACTIVE)
    (asserts! (is-none existing-vote) ERR_ALREADY_VOTED)
    (asserts! (is-some (index-of (get candidates election) candidate)) ERR_INVALID_CANDIDATE)
    
    (let ((current-candidate-votes (default-to u0 (get vote-count (map-get? election-votes {election-id: election-id, candidate: candidate})))))
        (map-set election-votes 
            {election-id: election-id, candidate: candidate}
            {vote-count: (+ current-candidate-votes u1)}
        )
        
        (map-set voter-records 
            {election-id: election-id, voter: tx-sender}
            {candidate: candidate, vote-block: current-block}
        )
        
        (map-set elections election-id (merge election {total-votes: (+ (get total-votes election) u1)}))
        (ok true)
    )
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
        
        (let ((new-end-block (+ (get end-block election) additional-blocks)))
            (map-set elections election-id (merge election {end-block: new-end-block}))
            (ok new-end-block)
        )
    )
)

(define-read-only (get-election (election-id uint))
    (map-get? elections election-id)
)

(define-read-only (get-election-results (election-id uint))
    (let ((election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND)))
        (asserts! (get is-finalized election) ERR_ELECTION_ONGOING)
        (ok {
            election: election,
            results: (map get-candidate-votes (get candidates election))
        })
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
        election (and 
                    (>= stacks-block-height (get start-block election))
                    (< stacks-block-height (get end-block election))
                    (not (get is-finalized election))
                 )
        false
    )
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

(define-read-only (get-election-candidates (election-id uint))
    (match (map-get? elections election-id)
        election (ok (get candidates election))
        ERR_ELECTION_NOT_FOUND
    )
)

(define-read-only (get-vote-breakdown (election-id uint))
    (let ((election (unwrap! (map-get? elections election-id) ERR_ELECTION_NOT_FOUND)))
        (ok {
            total-votes: (get total-votes election),
            candidates: (get candidates election),
            vote-counts: (map get-candidate-vote-count (get candidates election))
        })
    )
)

(define-read-only (get-candidate-vote-count (candidate (string-ascii 50)))
    {
        candidate: candidate,
        votes: (get vote-count (default-to {vote-count: u0} (map-get? election-votes {election-id: u1, candidate: candidate})))
    }
)

(define-read-only (is-election-ended (election-id uint))
    (match (map-get? elections election-id)
        election (>= stacks-block-height (get end-block election))
        false
    )
)

(define-read-only (get-contract-info)
    (ok {
        total-elections: (var-get election-counter),
        contract-owner: (var-get contract-owner),
        current-block: stacks-block-height
    })
)
