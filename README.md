# SocialRecoveryWallet

A social recovery wallet protocol that enables wallet recovery through trusted guardian networks with time-locked consensus mechanisms.

## Overview

This smart contract provides a decentralized approach to wallet recovery by leveraging a network of trusted guardians who can assist in recovering access to compromised or lost wallets. The protocol uses time-locked consensus voting and guardian bonding to ensure secure and fair recovery processes.

## Features

- **Wallet Owner Registration**: Create and manage vault profiles with trust scores
- **Guardian Network**: Register as a guardian to participate in recovery processes
- **Recovery Requests**: Initiate recovery requests with evidence for compromised wallets
- **Recovery Attestations**: Track confidence levels and statements from both parties
- **Challenge System**: Contest recovery requests through a formal dispute process
- **Guardian Voting**: Multiple guardians vote on disputed recovery cases
- **Bonding Mechanism**: Guardians post bonds to ensure honest participation
- **Trust Scoring**: Dynamic trust scores based on successful/failed recovery operations

## Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `VAULT_DEPLOYER` | `tx-sender` | Deployer of the contract |
| `ERR_UNAUTHORIZED` | `u100` | Unauthorized access attempt |
| `ERR_NOT_FOUND` | `u101` | Resource not found |
| `ERR_INVALID_AMOUNT` | `u102` | Invalid amount specified |
| `ERR_ALREADY_EXISTS` | `u103` | Resource already exists |
| `ERR_INVALID_STATUS` | `u104` | Invalid status for operation |
| `ERR_INSUFFICIENT_STAKE` | `u105` | Insufficient stake amount |
| `ERR_RECOVERY_EXPIRED` | `u106` | Recovery window expired |

## Configuration Variables

- **min-guardian-bond**: Minimum STX bond required for guardians (default: 1,000,000 microSTX)
- **recovery-window**: Time window for recovery in blocks (default: 1,008 blocks)
- **guardian-reward-pct**: Guardian reward percentage (default: 10%)

## Data Structures

### Wallet Owner
```clarity
{
  trust-score: uint,
  recoveries-completed: uint,
  vault-balance: uint,
  successful-defenses: uint,
  failed-defenses: uint,
  active: bool
}
```

### Guardian Network
```clarity
{
  recoveries-assisted: uint,
  bonds-posted: uint,
  trust-score: uint,
  active: bool
}
```

### Recovery Request
```clarity
{
  vault-owner: principal,
  claimant: principal,
  locked-funds: uint,
  recovery-evidence: string-ascii,
  status: string-ascii (pending | active | completed | disputed),
  initiated-at: uint,
  resolved-at: optional uint,
  challenged-at: optional uint
}
```

### Recovery Challenge
```clarity
{
  request-id: uint,
  objector: principal,
  objection-basis: string-ascii,
  status: string-ascii (open | voting | resolved),
  filed-at: uint,
  expires-at: uint,
  guardian-panel: list of principals (max 5),
  votes-for-owner: uint,
  votes-for-claimant: uint,
  resolved-for: optional principal
}
```

## Public Functions

### Account Management

#### `create-wallet-owner`
Initialize a new wallet owner profile.
```clarity
(create-wallet-owner)
```

#### `register-guardian-network`
Register as a guardian in the network.
```clarity
(register-guardian-network)
```

### Recovery Process

#### `initiate-recovery-request`
Start a recovery request for a compromised wallet.
```clarity
(initiate-recovery-request (vault-owner principal) (locked-funds uint) (recovery-evidence (string-ascii 500)))
```
- Transfers locked funds to contract
- Creates recovery request in pending state
- Increments guardian's recovery-assisted counter
- Returns request ID

#### `acknowledge-recovery-request`
Vault owner acknowledges and activates a recovery request.
```clarity
(acknowledge-recovery-request (request-id uint))
```
- Only callable by vault owner
- Changes status from pending to active

#### `finalize-recovery`
Claimant finalizes the recovery and claims funds.
```clarity
(finalize-recovery (request-id uint))
```
- Only callable by claimant
- Transfers locked funds to vault owner
- Updates recovery completion stats
- Increases trust scores

#### `submit-recovery-attestation`
Submit confidence level and statement about recovery.
```clarity
(submit-recovery-attestation (request-id uint) (confidence uint) (statement (string-ascii 500)))
```
- Callable by vault owner or claimant
- Confidence level: 1-5
- Only valid for completed recoveries

### Challenge & Voting System

#### `file-recovery-challenge`
Challenge an active recovery request.
```clarity
(file-recovery-challenge (request-id uint) (objection-basis (string-ascii 500)))
```
- Changes recovery status to disputed
- Creates challenge with open status
- Returns challenge ID

#### `enlist-guardian`
Join the guardian panel for a challenge.
```clarity
(enlist-guardian (challenge-id uint))
```
- Posts min-guardian-bond STX
- Adds guardian to panel (max 5)
- Transitions to voting when panel full

#### `cast-guardian-stance`
Vote on disputed recovery as enlisted guardian.
```clarity
(cast-guardian-stance (challenge-id uint) (back-owner bool))
```
- Only during voting phase
- Must be before recovery-window expires
- Records vote for owner or claimant

## Read-Only Functions

- `get-wallet-owner (owner principal)` - Retrieve wallet owner profile
- `get-guardian-network (guardian principal)` - Retrieve guardian profile
- `get-recovery-request (request-id uint)` - Retrieve recovery request details
- `get-recovery-attestation (request-id uint)` - Retrieve recovery attestation
- `get-recovery-challenge (challenge-id uint)` - Retrieve challenge details
- `get-next-request-id` - Get next recovery request ID
- `get-next-challenge-id` - Get next challenge ID

## Usage Example

### Basic Recovery Flow
1. Wallet owner registers with `create-wallet-owner`
2. Guardian registers with `register-guardian-network`
3. Guardian initiates recovery with `initiate-recovery-request`
4. Wallet owner acknowledges with `acknowledge-recovery-request`
5. Guardian finalizes with `finalize-recovery`
6. Both parties submit attestations with `submit-recovery-attestation`

### Disputed Recovery Flow
1. Either party files challenge with `file-recovery-challenge`
2. Guardians enlist with `enlist-guardian`
3. Once 5 guardians enlisted, voting begins
4. Guardians vote with `cast-guardian-stance`
5. Recovery window expires and verdict is determined

## Security Considerations

- **Guardian Bonding**: Guardians post collateral to ensure honest participation
- **Time Windows**: Recovery and voting phases have strict time limits
- **Trust Scoring**: Reputation system incentivizes honest behavior
- **Multi-Signature**: Up to 5 guardians vote on disputed cases
- **Status Validation**: Strict state transitions prevent invalid operations

## Error Handling

All operations return descriptive error codes indicating the failure reason. Check error constants above for details on each error type.