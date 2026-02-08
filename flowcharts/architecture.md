# TLIS(Time-Locked Intent System) Hook Architecture

## What is TLIS Hook?

**TLIS Hook** is a Uniswap V4 hook that gives traders a form of privacy to their trade settlement using **encryption + randomness**. 

Users submit encrypted swap intents that remain hidden for 5 minutes, then execute at **surprise prices** (market ± 1% random) determined by verifiable randomness from Drand. This makes MEV attacks unprofitable while adding a gamified trading experience where you might get lucky and beat the market - all within your safety bounds.

**Key Features:**
- > **Privacy:** Encrypted intents (5-min collection window)
- > **Surprise Pricing:** Random execution prices ± 1%
- > **Protected:** Always within your specified bounds
- > **Atomic:** Batch execution prevents manipulation

---

## Problems & Solutions

### > MEV Exploitation
**Problem:** 2-5% loss to sandwich attacks in standard V4 pools  
**Solution:** Time-locked encryption (5 min) + XOR with drand randomness → Zero mempool visibility

### > Privacy Leakage
**Problem:** All trade details public before execution  
**Solution:** Encrypted intents, decryption only at execution time → Temporal privacy

### > Predictable Execution
**Problem:** Deterministic prices enable JIT MEV attacks  
**Solution:** Surprise pricing (market ± 1% random) → Unpredictable execution

### > Front-Running
**Problem:** Transaction reordering extracts value  
**Solution:** Atomic batch execution with randomized prices → Front-running unprofitable

### > Slippage Manipulation
**Problem:** Wide slippage bounds exploited by attackers  
**Solution:** User-defined price bounds + surprise pricing → Protected within limits

---

## Key Innovations

### > Time-Locked Intent System (TLIS)
- Intents encrypted with future drand randomness (per-intent round)
- 5-minute collection window where trade flow completely hidden
- No trusted third party needed (drand = decentralized beacon)

### > Gamified Surprise Pricing
- Execution price = market ± 1% random (verifiable via drand)
- **Risk/Reward:** Wide bounds = more surprise, tight bounds = predictability
- **Protected:** Always clamped to user's min/max limits
- Makes MEV unprofitable while adding excitement to trading

### > Atomic Batch Execution
- All swaps execute in single `unlock()` → `unlockCallback()` transaction
- No partial execution, no inter-swap manipulation → Eliminates sandwich attacks

### > Decentralized Coordination
- Batch IDs from `timestamp / 300`, unlock time calculated deterministically
- Anyone can predict timing → Enables permissionless keeper network

### > Drand Integration
- Uses quicknet (3-second rounds) for encryption + randomness
- Decentralized, verifiable, unpredictable → Trustless randomness source

### > Escrow Settlement
- Users deposit tokens into `s_userBalances` mapping
- Hook debits inputs, credits outputs atomically → Autonomous execution without additional signatures

---

## High-Level Architecture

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

## User Flow Steps

1. **Deposit** - User deposits ETH/USDC into hook's escrow (`s_userBalances`)
2. **Submit** - User submits encrypted intent with price bounds (pays 0.001 ETH fee)
3. **Execute** - Keeper executes batch after time-lock expires, decrypts intents with drand
4. **Withdraw** - User withdraws resulting tokens from escrow

## Why This Works

**Privacy + Surprise = MEV Resistance**

The combination of time-locked encryption (hiding trade details) and random surprise pricing (unpredictable execution prices) creates a two-layer defense:

1. **First Layer (Encryption):** Attackers can't see trade flow during collection phase
2. **Second Layer (Randomness):** Even if encryption breaks, execution price is random ±1%

**Result:** Front-running and sandwich attacks become unprofitable because attackers can't:
- See intent details before batch closes (encrypted)
- Predict execution prices before drand reveals (random)
- Execute partial batches to extract value (atomic settlement)

**User Protection:** Price bounds ensure users never get worse than their specified limits, while surprise pricing gives them a chance to get better prices than market.

---

## The Innovation: Trading as a Game

**TLISHook transforms boring swaps into exciting gambles** - but with safety rails:

### > The Bet
- You're betting on randomness, not against the house
- Set your risk tolerance via bounds: tight bounds (safe) vs wide bounds (adventurous)
- Every trade is a mini-lottery where you might beat the market

### > The Randomness
- Verifiable via drand - provably fair, can't be manipulated
- Same randomness for everyone in the batch (no favoritism)
- ±1% range means real possibility of significantly better/worse prices

### > The Safety Net
- Can't lose more than your worst-case bound (minSqrtPriceX96/maxSqrtPriceX96)
- minAmountOut provides additional protection
- If random price exceeds your bound, you get your bound (best case for you)

### > The Strategy
- **Conservative:** Set bounds ±0.2% from market → guaranteed near-market execution
- **Moderate:** Set bounds ±2% from market → good chance of surprise upside
- **Aggressive:** Set bounds ±5% from market → high risk, high reward potential
- **Timing:** Trade during high volatility for bigger surprise potential

### > The Experience
**Traditional V4 swap:** "I'm selling 1 ETH at market price ~$2000"  
**TLISHook swap:** "I'm okay with $1950-$2050 for my ETH... let's see what I get! "  
→ Executes at $2014 → "YES! I beat the market! "  
→ Or $1964 → "Unlucky this time, but still within my limits "

**Result:** Trading becomes engaging, strategic, and fun - while being MORE secure than traditional swaps due to MEV protection. You're not just avoiding MEV extraction; you're actively participating in a fair game where luck might give you BETTER prices than market.