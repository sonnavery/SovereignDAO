# SovereignDAO

**Version:** 1.0.0

SovereignDAO is a full-stack DAO governance layer built on the Stacks blockchain using Clarity smart contracts. It provides token-weighted governance over protocol upgrades, treasury management, and contributor mandate assignments.

---

## Table of Contents

- [Features](#features)
- [Architecture Overview](#architecture-overview)
- [Governance Parameters](#governance-parameters)
- [Error Codes](#error-codes)
- [Contract Functions](#contract-functions)
  - [Membership](#membership)
  - [Treasury](#treasury)
  - [Proposals](#proposals)
  - [Voting](#voting)
  - [Execution](#execution)
  - [Admin](#admin)
  - [Read-Only](#read-only)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Features

- **Token-Weighted Voting**: Members are assigned voting power, and all votes are weighted accordingly.
- **Three Proposal Types**: Supports protocol upgrade proposals (signaling), treasury spend proposals (on-chain disbursement), and contributor mandate proposals (task assignment with optional reward).
- **Quorum and Threshold Enforcement**: Proposals must meet a configurable quorum percentage and pass threshold before execution.
- **On-Chain Treasury**: STX deposits are held by the contract and disbursed only through governance-approved proposals.
- **Contributor Mandates**: Assign and track contributor tasks with on-chain reward payments upon completion.
- **Admin Controls**: Contract owner can manage membership and toggle the DAO active state.

---

## Architecture Overview

```
Members (principals with voting power)
    |
    v
Proposals (upgrade / treasury / mandate)
    |
    v
Voting (token-weighted, time-bounded by block height)
    |
    v
Execution (automatic treasury transfers, mandate creation)
    |
    v
Mandate Completion (owner confirms, reward disbursed)
```

**Data structures:**

| Map | Key | Description |
|---|---|---|
| `members` | `principal` | Stores voting power, join block, and active status |
| `proposals` | `uint` (proposal ID) | Full proposal record including type, vote tallies, and execution state |
| `votes` | `{proposal-id, voter}` | Records each member's vote direction and power |
| `mandates` | `uint` (mandate ID) | Tracks contributor assignments, completion status, and reward amount |

---

## Governance Parameters

| Parameter | Value | Description |
|---|---|---|
| `VOTING_PERIOD` | 144 blocks | Approximate duration of 1 day on Stacks |
| `QUORUM_PERCENT` | 20% | Minimum percentage of total voting power that must participate |
| `PASS_THRESHOLD` | 51% | Minimum percentage of votes-for required to pass |

---

## Error Codes

| Code | Constant | Description |
|---|---|---|
| `u1000` | `ERR_UNAUTHORIZED` | Caller is not the contract owner |
| `u1001` | `ERR_ALREADY_MEMBER` | Principal is already a registered active member |
| `u1002` | `ERR_NOT_MEMBER` | Principal is not an active member |
| `u1003` | `ERR_PROPOSAL_NOT_FOUND` | No proposal exists with the given ID |
| `u1004` | `ERR_ALREADY_VOTED` | Caller has already voted on this proposal |
| `u1005` | `ERR_VOTING_CLOSED` | Voting period has ended or has not started |
| `u1006` | `ERR_VOTING_STILL_OPEN` | Cannot execute; voting period has not concluded |
| `u1007` | `ERR_PROPOSAL_NOT_PASSED` | Proposal did not meet quorum or pass threshold |
| `u1008` | `ERR_ALREADY_EXECUTED` | Proposal has already been executed |
| `u1009` | `ERR_INSUFFICIENT_FUNDS` | Treasury does not have enough STX |
| `u1010` | `ERR_INVALID_AMOUNT` | Amount must be greater than zero |
| `u1011` | `ERR_MANDATE_NOT_FOUND` | No mandate exists with the given ID |
| `u1012` | `ERR_MANDATE_ALREADY_COMPLETED` | Mandate has already been marked as completed |
| `u1013` | `ERR_INVALID_INPUT` | Input validation failed (empty title, empty description, etc.) |

---

## Contract Functions

### Membership

#### `add-member`

```
(define-public (add-member (who principal) (voting-power uint)) -> (response bool uint))
```

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address to add as a DAO member |
| `voting-power` | `uint` | The voting weight assigned to the member (must be > 0) |

Registers a new member with the specified voting power. Only callable by the contract owner. Increments total member count and total voting power.

#### `remove-member`

```
(define-public (remove-member (who principal)) -> (response bool uint))
```

| Parameter | Type | Description |
|---|---|---|
| `who` | `principal` | The address of the member to remove |

Deactivates an existing member and decrements total member count and voting power. Only callable by the contract owner. The member record is retained with `is-active` set to `false`.

---

### Treasury

#### `deposit`

```
(define-public (deposit (amount uint)) -> (response uint uint))
```

| Parameter | Type | Description |
|---|---|---|
| `amount` | `uint` | Amount of STX (in microSTX) to deposit |

Transfers STX from the caller to the contract and updates the internal treasury balance. Anyone can deposit. Returns the deposited amount on success.

---

### Proposals

#### `propose-upgrade`

```
(define-public (propose-upgrade (title (string-ascii 100)) (description (string-ascii 500))) -> (response uint uint))
```

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 100` | Short title for the upgrade proposal |
| `description` | `string-ascii 500` | Detailed description of the proposed upgrade |

Creates a signaling proposal for protocol upgrades. Upgrade proposals do not trigger any on-chain action when executed; they serve as a governance signal. Only active members can create proposals. Returns the new proposal ID.

#### `propose-treasury-spend`

```
(define-public (propose-treasury-spend
    (title (string-ascii 100))
    (description (string-ascii 500))
    (amount uint)
    (recipient principal)) -> (response uint uint))
```

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 100` | Short title for the treasury proposal |
| `description` | `string-ascii 500` | Detailed description and justification |
| `amount` | `uint` | Amount of STX to send from the treasury |
| `recipient` | `principal` | Address that will receive the funds if approved |

Creates a proposal to disburse STX from the DAO treasury. The requested amount must not exceed the current treasury balance at the time of proposal creation. Only active members can create proposals. Returns the new proposal ID.

#### `propose-mandate`

```
(define-public (propose-mandate
    (title (string-ascii 100))
    (description (string-ascii 500))
    (contributor principal)
    (mandate-desc (string-ascii 200))
    (reward uint)) -> (response uint uint))
```

| Parameter | Type | Description |
|---|---|---|
| `title` | `string-ascii 100` | Short title for the mandate proposal |
| `description` | `string-ascii 500` | Detailed description and justification |
| `contributor` | `principal` | Address of the contributor assigned the mandate |
| `mandate-desc` | `string-ascii 200` | Description of the work to be performed |
| `reward` | `uint` | STX reward paid upon mandate completion |

Creates a proposal to assign a contributor mandate. If approved and executed, a mandate record is created on-chain. The reward is paid from the treasury when the mandate is marked as completed. Only active members can create proposals. Returns the new proposal ID.

---

### Voting

#### `vote`

```
(define-public (vote (proposal-id uint) (in-favor bool)) -> (response bool uint))
```

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to vote on |
| `in-favor` | `bool` | `true` to vote for, `false` to vote against |

Casts a token-weighted vote on an open proposal. Each member can vote exactly once per proposal. The vote is weighted by the member's assigned voting power. The proposal's vote tallies are updated immediately.

---

### Execution

#### `execute-proposal`

```
(define-public (execute-proposal (proposal-id uint)) -> (response bool uint))
```

| Parameter | Type | Description |
|---|---|---|
| `proposal-id` | `uint` | The ID of the proposal to execute |

Executes a proposal after its voting period has ended. The proposal must meet both quorum (20% of total voting power) and pass threshold (51% votes-for). Anyone can call this function. Behavior depends on proposal type:

- **Upgrade (type 1)**: No on-chain action; serves as a governance signal.
- **Treasury (type 2)**: Transfers the specified STX amount from the contract to the designated recipient.
- **Mandate (type 3)**: Creates a new mandate record assigned to the designated contributor.

#### `complete-mandate`

```
(define-public (complete-mandate (mandate-id uint)) -> (response bool uint))
```

| Parameter | Type | Description |
|---|---|---|
| `mandate-id` | `uint` | The ID of the mandate to complete |

Marks a mandate as completed and pays the associated STX reward to the contributor. Only callable by the contract owner. The reward is deducted from the treasury balance.

---

### Admin

#### `set-dao-active`

```
(define-public (set-dao-active (active bool)) -> (response bool uint))
```

| Parameter | Type | Description |
|---|---|---|
| `active` | `bool` | `true` to activate, `false` to deactivate the DAO |

Toggles the DAO active state. Only callable by the contract owner.

---

### Read-Only

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-dao-info` | none | Tuple | Returns DAO name, active state, member count, total voting power, treasury balance, proposal count, and mandate count |
| `get-member` | `(who principal)` | `optional tuple` | Returns membership record for the given principal |
| `get-proposal` | `(proposal-id uint)` | `optional tuple` | Returns full proposal record |
| `get-vote` | `(proposal-id uint, voter principal)` | `optional tuple` | Returns vote record for a specific proposal and voter |
| `get-mandate` | `(mandate-id uint)` | `optional tuple` | Returns mandate record |
| `get-treasury-balance` | none | `uint` | Returns the current treasury balance |
| `is-dao-member` | `(who principal)` | `bool` | Returns whether the principal is an active member |
| `is-proposal-voting-open` | `(proposal-id uint)` | `bool` | Returns whether the proposal is within its voting window |
| `has-proposal-passed` | `(proposal-id uint)` | `bool` | Returns whether the proposal has met both quorum and pass threshold |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/) (for mainnet/testnet deployment)
- Node.js 18+ (optional, for integration tests)

### Setup

1. Install Clarinet if you have not already:

```bash
brew install clarinet
```

Or via cargo:

```bash
cargo install clarinet-cli
```

2. Create a new Clarinet project (or clone this repository):

```bash
clarinet new sovereign-dao
cd sovereign-dao
```

3. If starting from a new project, add the contract:

```bash
clarinet contract new sovereign-dao
```

4. Copy the Clarity contract source into `contracts/sovereign-dao.clar`.

5. Verify the project structure:

```
sovereign-dao/
  Clarinet.toml
  contracts/
    sovereign-dao.clar
  settings/
    Devnet.toml
    Testnet.toml
    Mainnet.toml
  tests/
```

6. Check that the contract compiles:

```bash
clarinet check
```

---

## Testing

### Console Testing

Launch the Clarinet console for interactive testing:

```bash
clarinet console
```

Example session:

```clarity
;; Add a member
(contract-call? .sovereign-dao add-member 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM u100)

;; Deposit STX into treasury
(contract-call? .sovereign-dao deposit u1000000)

;; Check DAO info
(contract-call? .sovereign-dao get-dao-info)

;; Create a proposal (as a member)
(contract-call? .sovereign-dao propose-upgrade "Enable stacking" "Proposal to enable stacking integration")

;; Vote on proposal 1
(contract-call? .sovereign-dao vote u1 true)

;; After voting period ends (advance chain tip), execute
(contract-call? .sovereign-dao execute-proposal u1)
```

### Unit Tests

Write unit tests in the `tests/` directory using Clarinet's Vitest integration:

```bash
clarinet test
```

---

## Deployment

### Devnet

Deploy to a local Devnet for development:

```bash
clarinet integrate
```

This starts a local Stacks node with the contract auto-deployed according to your `Devnet.toml` configuration.

### Testnet

1. Configure `settings/Testnet.toml` with your deployer wallet mnemonic and the Stacks testnet node URL.

2. Ensure the deployer account has sufficient testnet STX for transaction fees. Obtain testnet STX from the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

3. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

4. Deploy:

```bash
clarinet deployments apply --testnet
```

### Mainnet

1. Configure `settings/Mainnet.toml` with your deployer wallet details and the Stacks mainnet API endpoint.

2. Generate the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Review the generated plan carefully before applying.

4. Deploy:

```bash
clarinet deployments apply --mainnet
```

> **Important**: The `CONTRACT_OWNER` is permanently set to `tx-sender` at deployment time. Ensure you deploy from the intended admin wallet, as ownership cannot be transferred after deployment.

---

## Security Considerations

- **Immutable Ownership**: The `CONTRACT_OWNER` is set at deployment and cannot be changed. All admin functions (adding/removing members, completing mandates, toggling DAO state) are gated to this address.
- **Single Vote Per Member**: Each member can vote only once per proposal. Votes cannot be changed or revoked after casting.
- **No Re-Execution**: Proposals can only be executed once, preventing double-spend attacks on treasury proposals.
- **Treasury Balance Checks**: Both proposal creation and execution verify that sufficient funds exist in the treasury, though the balance may change between these two checkpoints.
- **Signaling-Only Upgrades**: Protocol upgrade proposals are signaling only and do not trigger on-chain state changes beyond the proposal record itself.
- **Block Height Timing**: Voting periods are measured in Stacks blocks (~10 minutes per block). A `VOTING_PERIOD` of 144 blocks corresponds to approximately 24 hours but may vary depending on block production times.

---

## License

This project is provided as-is. Specify your license terms here.