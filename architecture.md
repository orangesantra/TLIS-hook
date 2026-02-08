# TLISHook Architecture

## High-Level Architecture Diagram

```mermaid
flowchart LR
    %% User Layer
    User([👤 User])
    
    %% Hook Layer
    subgraph Hook["🔒 TLISHook Contract"]
        direction TB
        Deposit[Deposit Tokens<br/>depositTokens]
        Submit[Submit Intent<br/>submitIntent]
        Balance[(s_userBalances<br/>User Deposits)]
        Batches[(s_poolBatches<br/>Intent Storage)]
    end
    
    %% Batch Processing
    subgraph BatchProc["📦 Batch Management"]
        direction TB
        Encrypt[XOR Encrypt<br/>with drand round]
        Store[Store Encrypted<br/>Intent in Batch]
        Wait[⏰ Wait for<br/>unlockTime]
    end
    
    %% External Services
    Drand[🎲 Drand Oracle<br/>Timelock Randomness]
    
    %% Keeper Layer
    Keeper([🛡️ Keeper])
    
    %% Execution Layer
    subgraph Execution["⚡ Execution Engine"]
        direction TB
        Execute[executeBatch<br/>Validate & Decrypt]
        Unlock[poolManager.unlock<br/>Begin Atomic Tx]
        Callback[unlockCallback<br/>Execute Swaps]
        Surprise[Calculate Surprise Price<br/>market ± 1%]
        Swap[poolManager.swap<br/>Execute Trade]
        Settle[Settle Deltas<br/>settle & take]
    end
    
    %% Uniswap V4
    PoolMgr[🏊 PoolManager<br/>Uniswap V4 Core]
    
    %% Withdrawal
    Withdraw[Withdraw Results<br/>withdrawTokens]
    
    %% Flow connections
    User -->|1. Deposit ETH/USDC| Deposit
    Deposit --> Balance
    
    User -->|2. Submit Encrypted Intent<br/>+ 0.001 ETH fee| Submit
    Submit --> Encrypt
    Encrypt -->|Use drand round| Drand
    Encrypt --> Store
    Store --> Batches
    Batches --> Wait
    
    Wait -->|Batch unlocks after<br/>5min + 1min delay| Keeper
    Keeper -->|3. Execute Batch| Execute
    Execute -->|Decrypt with drand| Drand
    Execute --> Unlock
    
    Unlock -->|Trigger callback| Callback
    Callback -->|For each intent| Surprise
    Surprise -->|Get drand randomness| Drand
    Surprise --> Swap
    Swap -->|Submit swap| PoolMgr
    PoolMgr -->|Return delta| Settle
    
    Settle -->|Debit input from| Balance
    Settle -->|Credit output to| Balance
    Settle -->|settle/take| PoolMgr
    
    Balance -->|4. Withdraw tokens| Withdraw
    Withdraw --> User
    
    %% Styling
    classDef userClass fill:#3b82f6,stroke:#1e40af,color:#fff
    classDef hookClass fill:#8b5cf6,stroke:#6d28d9,color:#fff
    classDef externalClass fill:#10b981,stroke:#059669,color:#fff
    classDef execClass fill:#f59e0b,stroke:#d97706,color:#fff
    
    class User,Keeper userClass
    class Drand,PoolMgr externalClass
    class Execute,Unlock,Callback,Surprise,Swap,Settle execClass
```

## Component Descriptions

### 🔒 TLISHook Contract
- **depositTokens()**: Users deposit ETH/USDC into `s_userBalances` mapping
- **submitIntent()**: Users submit encrypted swap intents (pays 0.001 ETH fee)
- **s_userBalances**: Tracks user token deposits (escrow)
- **s_poolBatches**: Stores encrypted intents organized by batch ID

### 📦 Batch Management
- **XOR Encryption**: Intents encrypted with future drand round randomness
- **Batch Storage**: Intents collected for 5 minutes (c_batchDuration)
- **Time-Lock**: Batch unlocks after `endTime + 1 minute` (c_executionDelay)

### 🎲 Drand Oracle
- **Provides verifiable randomness** for time-locked decryption
- Each intent stores target `drandRound = getRoundAt(unlockTime)`
- Used for: (1) Decrypting intents, (2) Surprise price calculation

### 🛡️ Keeper/Executor
- **Registers with bond** (0.001 ETH minimum via `registerKeeper()`)
- **Executes batches** after unlockTime
- **Priority window**: First 60 seconds after unlock (keeper-only)
- **Receives reward**: 50% of batch fees (0.0015 ETH per 3 intents)

### ⚡ Execution Engine
1. **executeBatch()**: Validates timing, decrypts intents
2. **poolManager.unlock()**: Begins atomic transaction
3. **unlockCallback()**: Hook's callback function
4. **Calculate Surprise Price**: Market price ± 1% random deviation
5. **poolManager.swap()**: Execute trade at surprise price
6. **Settle Deltas**: Debit user deposits, credit outputs via settle/take

### 🏊 PoolManager (Uniswap V4)
- **Core AMM logic**: Manages liquidity pools
- **unlock/unlockCallback pattern**: Enables atomic multi-step operations
- **settle/take**: Settlement functions for token transfers

## Data Flow Summary

```
User Deposits → Encrypted Intent Submission → Batch Collection (5min) 
→ Time-Lock Expires → Keeper Executes → Drand Decryption 
→ Surprise Price Calculation → Atomic Swap Execution 
→ Settlement → User Withdraws Results
```

## Key Security Features

- 🔐 **MEV Protection**: Surprise pricing prevents front-running
- 🕒 **Privacy**: Time-locked encryption hides intent details
- 🛡️ **Slippage Protection**: User-defined min/max price bounds
- ⚛️ **Atomicity**: All swaps execute in single unlock callback
- 🎲 **Verifiable Randomness**: Drand provides unpredictable, fair pricing

---

## High-Level Architecture (Top-to-Bottom View)

```mermaid
flowchart TB
    User([👤 User])
    
    Deposit[💰 Deposit Tokens<br/>depositTokens]
    
    Submit[📝 Submit Encrypted Intent<br/>submitIntent<br/>Fee: 0.001 ETH]
    
    Batch[📦 Batch Collection<br/>5 minutes<br/>XOR Encryption]
    
    Lock[🔒 Time Lock<br/>Wait 1 minute<br/>Batch Closes]
    
    Keeper([🛡️ Keeper])
    
    Execute[⚡ Execute Batch<br/>executeBatch<br/>Decrypt with Drand]
    
    Surprise[🎲 Calculate Surprise Price<br/>Market ± 1%<br/>Clamp to User Bounds]
    
    Swap[🏊 Execute Swaps<br/>poolManager.swap<br/>Atomic Transaction]
    
    Settle[💱 Settle Balances<br/>Debit Inputs<br/>Credit Outputs]
    
    Withdraw[💸 Withdraw Tokens<br/>withdrawTokens]
    
    Done([✅ Complete])
    
    User -->|1| Deposit
    Deposit --> User
    User -->|2| Submit
    Submit --> Batch
    Batch --> Lock
    Lock --> Keeper
    Keeper -->|3| Execute
    Execute --> Surprise
    Surprise --> Swap
    Swap --> Settle
    Settle --> User
    User -->|4| Withdraw
    Withdraw --> Done
    
    classDef userClass fill:#3b82f6,stroke:#1e40af,color:#fff,stroke-width:3px,font-size:16px
    classDef processClass fill:#8b5cf6,stroke:#6d28d9,color:#fff,stroke-width:3px,font-size:16px
    classDef execClass fill:#f59e0b,stroke:#d97706,color:#fff,stroke-width:3px,font-size:16px
    
    class User,Keeper,Done userClass
    class Deposit,Submit,Batch,Lock,Withdraw processClass
    class Execute,Surprise,Swap,Settle execClass
```

### User Flow Steps

1. **Deposit** - User deposits ETH/USDC into hook
2. **Submit** - User submits encrypted intent (pays 0.001 ETH fee)
3. **Execute** - Keeper executes batch after time-lock expires
4. **Withdraw** - User withdraws resulting tokens

