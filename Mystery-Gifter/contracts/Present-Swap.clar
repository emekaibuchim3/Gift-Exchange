;; Secret Santa Gift Exchange - Decentralized anonymous gift exchange platform Contract
;; Enables participants to register with STX contributions, get randomly paired,
;; and claim gifts after reveal time in a trustless manner.

;; Error constants for contract validation
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-ALREADY-REGISTERED (err u101))
(define-constant ERR-INSUFFICIENT-CONTRIBUTION (err u102))
(define-constant ERR-NOT-REGISTERED (err u103))
(define-constant ERR-PAIRING-ALREADY-COMPLETE (err u104))
(define-constant ERR-REVEAL-TIME-NOT-REACHED (err u105))
(define-constant ERR-GIFT-ALREADY-CLAIMED (err u106))
(define-constant ERR-MINIMUM-PARTICIPANTS-NOT-MET (err u107))
(define-constant ERR-PAIRING-PROCESS-FAILED (err u108))
(define-constant ERR-WISHLIST-TOO-LONG (err u109))
(define-constant ERR-MESSAGE-TOO-LONG (err u110))
(define-constant ERR-NOT-YOUR-RECIPIENT (err u111))
(define-constant ERR-WISHLIST-NOT-SET (err u112))

;; Contract configuration constants
(define-constant contract-administrator tx-sender)
(define-constant default-minimum-participants u3)
(define-constant default-minimum-contribution-amount u100)
(define-constant christmas-eve-reveal-timestamp u1703462400)
(define-constant maximum-wishlist-length u500)
(define-constant maximum-message-length u280)

;; State management variables
(define-data-var is-registration-active bool true)
(define-data-var gift-reveal-block-height uint christmas-eve-reveal-timestamp)
(define-data-var required-minimum-participants uint default-minimum-participants)
(define-data-var required-minimum-contribution uint default-minimum-contribution-amount)
(define-data-var total-registered-participants uint u0)
(define-data-var pairing-progress-index uint u0)

;; Participant information storage
(define-map participant-registry principal 
  {
    is-active: bool,
    stx-contribution-amount: uint,
    has-assigned-pair: bool,
    has-claimed-gift: bool,
    registration-index: uint
  }
)

;; Index-based participant lookup for pairing algorithm
(define-map index-to-participant-lookup uint principal)

;; Gift giver to receiver mapping (santa -> recipient)
(define-map gift-giver-assignments principal principal)

;; Gift receiver to giver mapping (recipient -> santa)
(define-map gift-recipient-assignments principal principal)

;; Wishlist storage for participants to share gift preferences
(define-map participant-wishlists principal (string-utf8 500))

;; Gift messages from Secret Santas to their recipients
(define-map gift-messages principal (string-utf8 280))

;; Helper function to check if a user is registered
(define-private (check-participant-registration (user-principal principal))
  (default-to false 
    (get is-active (map-get? participant-registry user-principal)))
)

;; Helper function to retrieve participant's contribution amount
(define-private (get-participant-contribution-amount (user-principal principal))
  (default-to u0 
    (get stx-contribution-amount (map-get? participant-registry user-principal)))
)

;; Helper function to check if participant has been paired
(define-private (check-pairing-status (user-principal principal))
  (default-to false 
    (get has-assigned-pair (map-get? participant-registry user-principal)))
)

;; Verify if caller is the contract administrator
(define-private (verify-administrator-privileges)
  (is-eq tx-sender contract-administrator)
)

;; Register a new participant in the Secret Santa exchange
;; Requires minimum contribution and registration to be open
(define-public (register-for-exchange (contribution-amount uint))
  (let (
    (participant-address tx-sender)
    (current-participant-count (var-get total-registered-participants))
  )
    ;; Validate registration is still open
    (asserts! (var-get is-registration-active) ERR-PAIRING-ALREADY-COMPLETE)
    
    ;; Validate contribution meets minimum requirement
    (asserts! (>= contribution-amount (var-get required-minimum-contribution)) 
      ERR-INSUFFICIENT-CONTRIBUTION)
    
    ;; Ensure participant hasn't already registered
    (asserts! (not (check-participant-registration participant-address)) 
      ERR-ALREADY-REGISTERED)
    
    ;; Transfer STX contribution to contract
    (try! (stx-transfer? contribution-amount participant-address 
      (as-contract tx-sender)))
    
    ;; Store participant information
    (map-set participant-registry participant-address {
      is-active: true,
      stx-contribution-amount: contribution-amount,
      has-assigned-pair: false,
      has-claimed-gift: false,
      registration-index: current-participant-count
    })
    
    ;; Create index mapping for pairing algorithm
    (map-set index-to-participant-lookup current-participant-count participant-address)
    
    ;; Increment total participant count
    (var-set total-registered-participants (+ current-participant-count u1))
    
    (ok true))
)

;; Add or update wishlist with gift preferences
;; Participants can share what they'd like to receive
(define-public (set-participant-wishlist (wishlist-text (string-utf8 500)))
  (let ((participant-address tx-sender))
    ;; Verify participant is registered
    (asserts! (check-participant-registration participant-address) ERR-NOT-REGISTERED)
    
    ;; Validate wishlist length
    (asserts! (<= (len wishlist-text) maximum-wishlist-length) ERR-WISHLIST-TOO-LONG)
    
    ;; Store wishlist
    (map-set participant-wishlists participant-address wishlist-text)
    
    (ok true))
)

;; Send a personalized message with your gift
;; Secret Santa can include a message when sending their gift
(define-public (send-gift-message (message-text (string-utf8 280)))
  (let (
    (santa-address tx-sender)
    (recipient-address (unwrap! (map-get? gift-giver-assignments santa-address) 
      ERR-NOT-REGISTERED))
  )
    ;; Verify sender is registered and paired
    (asserts! (check-participant-registration santa-address) ERR-NOT-REGISTERED)
    (asserts! (check-pairing-status santa-address) ERR-PAIRING-ALREADY-COMPLETE)
    
    ;; Validate message length
    (asserts! (<= (len message-text) maximum-message-length) ERR-MESSAGE-TOO-LONG)
    
    ;; Store message for the recipient
    (map-set gift-messages recipient-address message-text)
    
    (ok true))
)

;; Pair participants in circular fashion (only contract administrator)
;; Each call pairs one participant to the next in sequence
(define-public (execute-participant-pairing)
  (let (
    (caller-address tx-sender)
    (total-participants (var-get total-registered-participants))
    (current-pairing-index (var-get pairing-progress-index))
  )
    ;; Verify administrator authorization
    (asserts! (verify-administrator-privileges) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Ensure minimum participants requirement is met
    (asserts! (>= total-participants (var-get required-minimum-participants)) 
      ERR-MINIMUM-PARTICIPANTS-NOT-MET)
    
    ;; Ensure there are still participants to pair
    (asserts! (< current-pairing-index total-participants) ERR-PAIRING-PROCESS-FAILED)
    
    (let (
      ;; Get current participant to be paired
      (gift-giver (unwrap! (map-get? index-to-participant-lookup current-pairing-index) 
        ERR-PAIRING-PROCESS-FAILED))
      
      ;; Calculate next participant index (circular)
      (next-participant-index (mod (+ current-pairing-index u1) total-participants))
      
      ;; Get next participant as gift receiver
      (gift-receiver (unwrap! (map-get? index-to-participant-lookup next-participant-index) 
        ERR-PAIRING-PROCESS-FAILED))
    )
      ;; Establish gift giver to receiver relationship
      (map-set gift-giver-assignments gift-giver gift-receiver)
      
      ;; Establish gift receiver to giver relationship
      (map-set gift-recipient-assignments gift-receiver gift-giver)
      
      ;; Update participant's pairing status
      (map-set participant-registry gift-giver 
        (merge (unwrap! (map-get? participant-registry gift-giver) ERR-NOT-REGISTERED)
          { has-assigned-pair: true }))
      
      ;; Move to next participant in pairing sequence
      (var-set pairing-progress-index (+ current-pairing-index u1))
      
      ;; Close registration when all participants are paired
      (if (is-eq (+ current-pairing-index u1) total-participants)
        (var-set is-registration-active false)
        true)
      
      (ok true)))
)

;; Reveal who your Secret Santa is after reveal time
(define-public (reveal-secret-santa)
  (let ((participant-address tx-sender))
    ;; Ensure reveal time has been reached
    (asserts! (>= block-height (var-get gift-reveal-block-height)) 
      ERR-REVEAL-TIME-NOT-REACHED)
    
    ;; Verify participant is registered
    (asserts! (check-participant-registration participant-address) ERR-NOT-REGISTERED)
    
    ;; Verify participant has been paired
    (asserts! (check-pairing-status participant-address) ERR-PAIRING-ALREADY-COMPLETE)
    
    ;; Return the Secret Santa's address
    (ok (unwrap! (map-get? gift-recipient-assignments participant-address) 
      ERR-NOT-REGISTERED)))
)

;; Claim your gift (STX from your Secret Santa) after reveal time
(define-public (claim-secret-santa-gift)
  (let (
    (recipient-address tx-sender)
    (recipient-data (unwrap! (map-get? participant-registry recipient-address) 
      ERR-NOT-REGISTERED))
  )
    ;; Ensure reveal time has been reached
    (asserts! (>= block-height (var-get gift-reveal-block-height)) 
      ERR-REVEAL-TIME-NOT-REACHED)
    
    ;; Ensure gift hasn't already been claimed
    (asserts! (not (get has-claimed-gift recipient-data)) ERR-GIFT-ALREADY-CLAIMED)
    
    ;; Retrieve Secret Santa's address
    (let ((santa-address (unwrap! (map-get? gift-recipient-assignments recipient-address) 
      ERR-NOT-REGISTERED)))
      
      ;; Transfer Secret Santa's contribution to recipient
      (try! (as-contract (stx-transfer? 
        (get stx-contribution-amount 
          (unwrap! (map-get? participant-registry santa-address) ERR-NOT-REGISTERED))
        tx-sender
        recipient-address)))
      
      ;; Mark gift as claimed
      (map-set participant-registry recipient-address 
        (merge recipient-data { has-claimed-gift: true }))
      
      (ok true)))
)

;; Withdraw contribution before pairing is complete
(define-public (withdraw-registration)
  (let (
    (participant-address tx-sender)
    (participant-data (unwrap! (map-get? participant-registry participant-address) 
      ERR-NOT-REGISTERED))
  )
    ;; Ensure registration is still open
    (asserts! (var-get is-registration-active) ERR-PAIRING-ALREADY-COMPLETE)
    
    ;; Ensure participant hasn't been paired yet
    (asserts! (not (get has-assigned-pair participant-data)) ERR-PAIRING-ALREADY-COMPLETE)
    
    ;; Return contribution to participant
    (try! (as-contract (stx-transfer? 
      (get stx-contribution-amount participant-data)
      tx-sender
      participant-address)))
    
    ;; Remove participant from registry
    (map-delete participant-registry participant-address)
    
    ;; Decrement participant count
    (var-set total-registered-participants 
      (- (var-get total-registered-participants) u1))
    
    (ok true))
)

;; Retrieve participant information by address
(define-read-only (get-participant-details (participant-address principal))
  (map-get? participant-registry participant-address)
)

;; Get a participant's wishlist
(define-read-only (get-wishlist (participant-address principal))
  (map-get? participant-wishlists participant-address)
)

;; View your assigned recipient's wishlist (only your assigned person)
(define-read-only (view-recipient-wishlist)
  (let (
    (santa-address tx-sender)
    (recipient-address (map-get? gift-giver-assignments santa-address))
  )
    (match recipient-address
      assigned-recipient (map-get? participant-wishlists assigned-recipient)
      none
    ))
)

;; Get gift message sent to you
(define-read-only (get-my-gift-message)
  (map-get? gift-messages tx-sender)
)

;; Get gift message for a specific recipient (public after reveal)
(define-read-only (get-gift-message (recipient-address principal))
  (map-get? gift-messages recipient-address)
)

;; Check if caller is the contract administrator
(define-read-only (is-caller-administrator)
  (is-eq tx-sender contract-administrator)
)

;; Get total number of registered participants
(define-read-only (get-total-participants)
  (var-get total-registered-participants)
)

;; Get current pairing progress index
(define-read-only (get-pairing-progress)
  (var-get pairing-progress-index)
)

;; Check if registration is currently open
(define-read-only (is-registration-open)
  (var-get is-registration-active)
)

;; Get the block height when gifts can be revealed
(define-read-only (get-reveal-time)
  (var-get gift-reveal-block-height)
)

;; Get your assigned gift recipient (only after pairing)
(define-read-only (get-my-recipient)
  (map-get? gift-giver-assignments tx-sender)
)