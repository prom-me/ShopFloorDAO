# ShopFloorDAO

Workplace democracy through secure contract-ratification votes and labor-relations ballots.

ShopFloorDAO enables workers to propose, discuss, and ratify collective-bargaining agreements and labor-relations measures via on-chain voting on the Stacks blockchain. All tallies are transparent and results are tamper-proof.

## Features

- **Member Registry**: Admins register, deactivate, and reactivate union members who serve as eligible voters.
- **Role-Based Access Control**: A contract owner and configurable admin/steward roster govern administrative actions.
- **Ballot Creation**: Admins create time-limited ballots of two types -- contract ratification and labor relations.
- **On-Chain Voting**: Registered members cast for, against, or abstain votes with one-vote-per-member enforcement.
- **Quorum and Approval Thresholds**: Configurable governance parameters determine whether a ballot passes. Abstentions count toward quorum but not toward the approval calculation.
- **Transparent Finalization**: Anyone can finalize an expired ballot; the contract computes the outcome deterministically from on-chain data.

## Architecture

### Constants

| Name | Value | Description |
|------|-------|-------------|
| `BALLOT_TYPE_CONTRACT_RATIFICATION` | `u1` | Ballot type for contract ratification votes |
| `BALLOT_TYPE_LABOR_RELATIONS` | `u2` | Ballot type for labor-relations measures |
| `STATUS_ACTIVE` | `u1` | Ballot is open for voting |
| `STATUS_PASSED` | `u2` | Ballot passed after finalization |
| `STATUS_REJECTED` | `u3` | Ballot rejected after finalization |

### Error Codes

| Code | Constant | Meaning |
|------|----------|---------|
| `u1000` | `ERR_NOT_AUTHORIZED` | Caller lacks permission for this action |
| `u1001` | `ERR_ALREADY_MEMBER` | Principal is already a registered member |
| `u1002` | `ERR_NOT_MEMBER` | Principal is not a registered active member |
| `u1003` | `ERR_BALLOT_NOT_FOUND` | No ballot exists with the given ID |
| `u1004` | `ERR_BALLOT_NOT_ACTIVE` | Ballot is not in active status |
| `u1005` | `ERR_ALREADY_VOTED` | Member has already voted on this ballot |
| `u1006` | `ERR_BALLOT_STILL_ACTIVE` | Ballot voting window has not yet closed |
| `u1007` | `ERR_INVALID_PARAMS` | One or more parameters are out of range |
| `u1008` | `ERR_BALLOT_EXPIRED` | Ballot voting window has passed |
| `u1009` | `ERR_ALREADY_FINALIZED` | Ballot has already been finalized |
| `u1010` | `ERR_NOT_ADMIN` | Caller is not an admin |
| `u1011` | `ERR_CANNOT_REMOVE_OWNER` | The contract owner cannot be removed as admin |

## Contract Functions

### Admin Functions

#### `add-admin`

```
(define-public (add-admin (new-admin principal)))
```

**Parameters:**
- `new-admin` (principal): The address to grant admin/steward privileges.

**Purpose:** Adds a new admin (union steward) who can create ballots and manage members. Callable by existing admins or the contract owner.

---

#### `remove-admin`

```
(define-public (remove-admin (target principal)))
```

**Parameters:**
- `target` (principal): The admin address to remove.

**Purpose:** Revokes admin privileges from the target address. The contract owner cannot be removed. Callable by admins or the contract owner.

---

#### `register-member`

```
(define-public (register-member (member principal)))
```

**Parameters:**
- `member` (principal): The address to register as a union member.

**Purpose:** Registers a new union member as an eligible voter. Records the registration block height and increments the total member count. Fails if the principal is already registered.

---

#### `deactivate-member`

```
(define-public (deactivate-member (member principal)))
```

**Parameters:**
- `member` (principal): The active member to deactivate.

**Purpose:** Marks a member as inactive (e.g., when a worker leaves the union). Decrements the total member count. The member record is retained and can be reactivated later.

---

#### `reactivate-member`

```
(define-public (reactivate-member (member principal)))
```

**Parameters:**
- `member` (principal): The inactive member to reactivate.

**Purpose:** Restores voting eligibility for a previously deactivated member. Increments the total member count.

---

#### `set-thresholds`

```
(define-public (set-thresholds (new-quorum uint) (new-approval uint)))
```

**Parameters:**
- `new-quorum` (uint): Quorum percentage required for a valid vote (1--100).
- `new-approval` (uint): Approval percentage of decisive votes required to pass (1--100).

**Purpose:** Updates governance parameters. Only the contract owner can call this function. Both values must be between 1 and 100 inclusive.

### Ballot Lifecycle Functions

#### `create-ballot`

```
(define-public (create-ballot
    (title (string-ascii 80))
    (description (string-ascii 256))
    (ballot-type uint)
    (duration uint)))
```

**Parameters:**
- `title` (string-ascii 80): Short title for the ballot.
- `description` (string-ascii 256): Detailed description of the measure.
- `ballot-type` (uint): `u1` for contract ratification, `u2` for labor relations.
- `duration` (uint): Number of blocks the voting window stays open.

**Purpose:** Creates a new ballot with an auto-incremented ID. The ballot becomes active immediately and expires after `duration` blocks. Returns the new ballot ID on success.

---

#### `cast-vote`

```
(define-public (cast-vote (ballot-id uint) (choice uint)))
```

**Parameters:**
- `ballot-id` (uint): The ID of the ballot to vote on.
- `choice` (uint): `u1` = for, `u2` = against, `u3` = abstain.

**Purpose:** Records a member's vote on an active, non-expired ballot. Each member may vote only once per ballot. Updates the ballot's running tallies.

---

#### `finalize-ballot`

```
(define-public (finalize-ballot (ballot-id uint)))
```

**Parameters:**
- `ballot-id` (uint): The ID of the ballot to finalize.

**Purpose:** Closes an expired ballot and computes the outcome. A ballot passes if (a) quorum is met based on total votes cast relative to total membership, and (b) the percentage of for-votes among decisive votes (for + against, excluding abstentions) meets or exceeds the approval threshold. Returns `true` if passed, `false` if rejected. Can be called by anyone.

### Read-Only Functions

#### `get-ballot`

```
(define-read-only (get-ballot (ballot-id uint)))
```

Returns the full ballot record for the given ID, or `none` if it does not exist.

---

#### `get-ballot-count`

```
(define-read-only (get-ballot-count))
```

Returns the current ballot counter (the ID of the most recently created ballot).

---

#### `is-member`

```
(define-read-only (is-member (who principal)))
```

Returns `true` if the principal is a registered, active member.

---

#### `get-member-info`

```
(define-read-only (get-member-info (who principal)))
```

Returns the member record including `registered-at` block height and `is-active` status, or `none`.

---

#### `is-admin`

```
(define-read-only (is-admin (who principal)))
```

Returns `true` if the principal is an admin or the contract owner.

---

#### `get-vote`

```
(define-read-only (get-vote (ballot-id uint) (voter principal)))
```

Returns the voter's choice on the specified ballot, or `none` if they have not voted.

---

#### `has-voted`

```
(define-read-only (has-voted (ballot-id uint) (voter principal)))
```

Returns `true` if the member has already cast a vote on the given ballot.

---

#### `get-thresholds`

```
(define-read-only (get-thresholds))
```

Returns the current quorum and approval percentages as a tuple `{ quorum, approval }`.

---

#### `get-total-members`

```
(define-read-only (get-total-members))
```

Returns the number of currently active registered members.

---

#### `get-ballot-results`

```
(define-read-only (get-ballot-results (ballot-id uint)))
```

Returns a summary tuple containing `votes-for`, `votes-against`, `votes-abstain`, `status`, and `total-votes` for the specified ballot. Returns an error if the ballot does not exist.

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/) (for mainnet/testnet deployment)

### Project Setup

1. Install Clarinet:

```bash
brew install clarinet
```

Or follow the [Clarinet installation guide](https://github.com/hirosystems/clarinet#installation) for other platforms.

2. Create a new Clarinet project:

```bash
clarinet new shopfloordao
cd shopfloordao
```

3. Place the contract source file at `contracts/shopfloordao.clar`.

4. Register the contract in `Clarinet.toml` under `[contracts]`:

```toml
[contracts.shopfloordao]
path = "contracts/shopfloordao.clar"
clarity_version = 2
epoch = 2.5
```

5. Validate the contract:

```bash
clarinet check
```

6. Launch the interactive console for local testing:

```bash
clarinet console
```

### Running Tests

Write tests in the `tests/` directory using Vitest and the Clarinet SDK:

```bash
npm test
```

Or run tests through Clarinet directly:

```bash
clarinet test
```

## Deployment

### Devnet (Local)

Start a local Stacks devnet with Clarinet:

```bash
clarinet integrate
```

This launches a full local Stacks node, Bitcoin node, and API. The contract is automatically deployed to devnet using the deployer wallet defined in `settings/Devnet.toml`.

### Testnet

1. Configure your deployer wallet in `settings/Testnet.toml`:

```toml
[network]
name = "testnet"
deployment_fee_rate = 10

[accounts.deployer]
mnemonic = "<your-testnet-mnemonic>"
```

2. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

3. Deploy to testnet:

```bash
clarinet deployments apply --testnet
```

### Mainnet

1. Configure your deployer wallet in `settings/Mainnet.toml` with a funded mainnet account.

2. Generate a deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Review the generated deployment plan carefully, then apply:

```bash
clarinet deployments apply --mainnet
```

**Important:** Verify the contract thoroughly on devnet and testnet before mainnet deployment. Once deployed, the contract is immutable.

## Usage Example

The following sequence illustrates a typical workflow in a Clarinet console session:

```clarity
;; 1. Register members (as contract deployer)
(contract-call? .shopfloordao register-member 'ST1MEMBER1...)
(contract-call? .shopfloordao register-member 'ST2MEMBER2...)

;; 2. Create a contract-ratification ballot (open for 144 blocks, ~1 day)
(contract-call? .shopfloordao create-ballot
  "2026 CBA Ratification"
  "Vote to ratify the proposed 2026 collective bargaining agreement."
  u1
  u144)

;; 3. Members cast votes
(contract-call? .shopfloordao cast-vote u1 u1)  ;; vote FOR
(contract-call? .shopfloordao cast-vote u1 u2)  ;; vote AGAINST

;; 4. After the voting window expires, finalize the ballot
(contract-call? .shopfloordao finalize-ballot u1)

;; 5. Check results
(contract-call? .shopfloordao get-ballot-results u1)
```

## Security Considerations

- **Access Control**: Administrative functions are restricted to the contract owner and designated admins. Only active members may vote.
- **Single Vote Enforcement**: The contract prevents double voting through a composite key in the votes map.
- **Immutable Votes**: Once cast, votes cannot be changed or retracted.
- **Block-Height Expiry**: Ballot expiration is based on Stacks block height, not wall-clock time, preventing timestamp manipulation.
- **Threshold Bounds**: Quorum and approval thresholds are validated to be between 1 and 100 inclusive.
- **Owner Protection**: The contract owner cannot be removed from the admin roster.

## License

This project is unlicensed. Specify a license before distributing.