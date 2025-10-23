# Secret Santa Gift Exchange Smart Contract

A decentralized anonymous gift exchange platform built on Stacks blockchain that enables participants to register with STX contributions, get randomly paired, and claim gifts after reveal time in a trustless manner.

## Overview

This smart contract implements a Secret Santa gift exchange system where:
- Participants register by contributing STX tokens
- An administrator pairs participants in a circular fashion
- Participants can share wishlists and send gift messages
- After a reveal time, participants can discover their Secret Santa and claim their gift

## Features

- **Trustless Registration**: Participants contribute STX tokens that are held by the contract
- **Anonymous Pairing**: Circular pairing algorithm ensures everyone gives and receives
- **Wishlist System**: Participants can share gift preferences (up to 500 characters)
- **Gift Messages**: Secret Santas can send personalized messages (up to 280 characters)
- **Time-locked Reveals**: Gifts can only be claimed after a specified block height
- **Withdrawal Option**: Participants can withdraw before pairing is complete

## Contract Constants

### Configuration
- `contract-administrator`: The deployer address with pairing privileges
- `default-minimum-participants`: 3 participants minimum
- `default-minimum-contribution-amount`: 100 STX minimum contribution
- `christmas-eve-reveal-timestamp`: Default reveal time (Unix timestamp)
- `maximum-wishlist-length`: 500 characters
- `maximum-message-length`: 280 characters

### Error Codes
- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-ALREADY-REGISTERED (u101)`: Participant already registered
- `ERR-INSUFFICIENT-CONTRIBUTION (u102)`: Contribution below minimum
- `ERR-NOT-REGISTERED (u103)`: Participant not found in registry
- `ERR-PAIRING-ALREADY-COMPLETE (u104)`: Pairing process finished
- `ERR-REVEAL-TIME-NOT-REACHED (u105)`: Too early to reveal/claim
- `ERR-GIFT-ALREADY-CLAIMED (u106)`: Gift already claimed
- `ERR-MINIMUM-PARTICIPANTS-NOT-MET (u107)`: Not enough participants
- `ERR-PAIRING-PROCESS-FAILED (u108)`: Pairing algorithm error
- `ERR-WISHLIST-TOO-LONG (u109)`: Wishlist exceeds 500 characters
- `ERR-MESSAGE-TOO-LONG (u110)`: Message exceeds 280 characters
- `ERR-NOT-YOUR-RECIPIENT (u111)`: Not assigned to this recipient
- `ERR-WISHLIST-NOT-SET (u112)`: Wishlist not configured

## Public Functions

### Registration Phase

#### `register-for-exchange`
```clarity
(register-for-exchange (contribution-amount uint))
```
Register for the Secret Santa exchange by contributing STX tokens.
- **Parameters**: `contribution-amount` - Amount of STX to contribute (minimum 100)
- **Returns**: `(ok true)` on success
- **Requirements**: Registration must be open, contribution meets minimum, not already registered

#### `set-participant-wishlist`
```clarity
(set-participant-wishlist (wishlist-text (string-utf8 500)))
```
Set or update your gift wishlist.
- **Parameters**: `wishlist-text` - Your gift preferences (max 500 characters)
- **Returns**: `(ok true)` on success
- **Requirements**: Must be registered

#### `withdraw-registration`
```clarity
(withdraw-registration)
```
Withdraw from the exchange before pairing is complete.
- **Returns**: `(ok true)` and refunds your contribution
- **Requirements**: Registration still open, not yet paired

### Pairing Phase (Administrator Only)

#### `execute-participant-pairing`
```clarity
(execute-participant-pairing)
```
Pair one participant with their gift recipient. Must be called once per participant.
- **Returns**: `(ok true)` on success
- **Requirements**: Only administrator, minimum participants met, pairing not complete
- **Note**: Closes registration when all participants are paired

### Gift Exchange Phase

#### `send-gift-message`
```clarity
(send-gift-message (message-text (string-utf8 280)))
```
Send a personalized message to your assigned recipient.
- **Parameters**: `message-text` - Your gift message (max 280 characters)
- **Returns**: `(ok true)` on success
- **Requirements**: Must be registered and paired

### Reveal Phase

#### `reveal-secret-santa`
```clarity
(reveal-secret-santa)
```
Discover who your Secret Santa is after reveal time.
- **Returns**: `(ok principal)` - Your Secret Santa's address
- **Requirements**: Reveal time reached, registered and paired

#### `claim-secret-santa-gift`
```clarity
(claim-secret-santa-gift)
```
Claim your gift (STX contribution from your Secret Santa).
- **Returns**: `(ok true)` and transfers STX to your wallet
- **Requirements**: Reveal time reached, not already claimed

## Read-Only Functions

### Participant Information
- `get-participant-details (participant-address principal)`: Get participant registry data
- `get-wishlist (participant-address principal)`: Get any participant's wishlist
- `view-recipient-wishlist ()`: View your assigned recipient's wishlist only
- `get-my-gift-message ()`: Get the gift message sent to you
- `get-gift-message (recipient-address principal)`: Get any recipient's gift message

### Contract Status
- `is-caller-administrator ()`: Check if caller is the administrator
- `get-total-participants ()`: Get total registered participant count
- `get-pairing-progress ()`: Get current pairing index
- `is-registration-open ()`: Check if registration is active
- `get-reveal-time ()`: Get the reveal block height
- `get-my-recipient ()`: Get your assigned recipient's address (after pairing)

## Usage Flow

1. **Registration**
   - Participants call `register-for-exchange` with STX contribution
   - Optionally set wishlist using `set-participant-wishlist`

2. **Pairing** (Administrator)
   - Once minimum participants met, administrator calls `execute-participant-pairing` repeatedly
   - Each call pairs one participant until all are paired
   - Registration closes automatically when pairing completes

3. **Gift Exchange**
   - Participants can view their recipient using `get-my-recipient`
   - Check recipient's wishlist with `view-recipient-wishlist`
   - Send personalized message using `send-gift-message`

4. **Reveal**
   - After reveal block height is reached:
   - Call `reveal-secret-santa` to see who gave you a gift
   - Call `claim-secret-santa-gift` to receive the STX contribution
   - View your gift message with `get-my-gift-message`

## Data Structures

### Participant Registry
```clarity
{
  is-active: bool,
  stx-contribution-amount: uint,
  has-assigned-pair: bool,
  has-claimed-gift: bool,
  registration-index: uint
}
```

### Pairing Maps
- `gift-giver-assignments`: Maps givers to their recipients
- `gift-recipient-assignments`: Maps recipients to their givers
- `index-to-participant-lookup`: Maps indices to participant addresses

## Security Considerations

- Only the contract administrator can execute pairing
- STX contributions are locked in the contract until claim time
- Participants cannot see their Secret Santa until reveal time
- Circular pairing ensures everyone gives and receives exactly once
- Withdrawal only allowed before pairing begins
- Gifts can only be claimed once

## Deployment Notes

- Set `christmas-eve-reveal-timestamp` to desired reveal block height
- Adjust `default-minimum-contribution-amount` for your exchange scale
- Ensure `required-minimum-participants` meets your group size
- The deployer automatically becomes the contract administrator