# TLISHook Flow Example

## Complete Flow with Alice, Bob, and Carol

```mermaid
flowchart TB
    subgraph Users[👥 Users - Timestamp 7200]
        Alice([👩 Alice<br/>Has: 1 ETH])
        Bob([👨 Bob<br/>Has: 2000 USDC])
        Carol([👩‍🦰 Carol<br/>Has: 0.5 ETH])
    end
    
    subgraph Deposit[💰 Step 1: Deposit Tokens]
        DepA[Alice deposits<br/>1 ETH]
        DepB[Bob deposits<br/>2000 USDC]
        DepC[Carol deposits<br/>0.5 ETH]
    end
    
    subgraph Submit[📝 Step 2: Submit Encrypted Intents - Batch #24]
        IntentA[Alice Intent<br/>Sell 1 ETH<br/>Price: $1950-$2050<br/>Encrypted]
        IntentB[Bob Intent<br/>Buy with 2000 USDC<br/>Price: $1900-$2050<br/>Encrypted]
        IntentC[Carol Intent<br/>Sell 0.5 ETH<br/>Price: $1980-$2020<br/>Encrypted]
    end
    
    subgraph Wait[⏳ Step 3: Time Lock]
        Batch24[📦 Batch #24 Closes<br/>Timestamp: 7500<br/>Intents Locked]
        Lock[🔒 Wait 60 seconds<br/>Unlock: 7560]
        Drand[🎲 Drand Round #12345<br/>Published at 7560]
    end
    
    subgraph Execute[⚡ Step 4: Keeper Executes - Timestamp 7575]
        Keeper([🛡️ Keeper David])
        Decrypt[🔓 Decrypt All Intents<br/>XOR with drand]
        
        PriceA[Alice Surprise: $1964<br/>-1.8% unlucky]
        PriceB[Bob Surprise: $2014<br/>+0.7% lucky]
        PriceC[Carol Surprise: $2020<br/>Clamped to max]
        
        SwapA[🏊 Alice Swap<br/>1 ETH → 1964 USDC]
        SwapB[🏊 Bob Swap<br/>2000 USDC → 0.993 ETH]
        SwapC[🏊 Carol Swap<br/>0.5 ETH → 1010 USDC]
    end
    
    subgraph Results[💱 Step 5: Settlement]
        BalA[Alice Balance<br/>0 ETH, 1964 USDC]
        BalB[Bob Balance<br/>0.993 ETH, 0 USDC]
        BalC[Carol Balance<br/>0 ETH, 1010 USDC]
    end
    
    subgraph Withdraw[💸 Step 6: Withdraw]
        WithA[Alice withdraws<br/>1964 USDC]
        WithB[Bob withdraws<br/>0.993 ETH]
        WithC[Carol withdraws<br/>1010 USDC]
    end
    
    subgraph Final[✅ Complete]
        Done1([Alice: 1964 USDC])
        Done2([Bob: 0.993 ETH])
        Done3([Carol: 1010 USDC])
    end
    
    Alice --> DepA
    Bob --> DepB
    Carol --> DepC
    
    DepA --> IntentA
    DepB --> IntentB
    DepC --> IntentC
    
    IntentA & IntentB & IntentC --> Batch24
    Batch24 --> Lock
    Lock --> Drand
    Drand --> Keeper
    
    Keeper --> Decrypt
    
    Decrypt --> PriceA
    Decrypt --> PriceB
    Decrypt --> PriceC
    
    PriceA --> SwapA
    PriceB --> SwapB
    PriceC --> SwapC
    
    SwapA --> BalA
    SwapB --> BalB
    SwapC --> BalC
    
    BalA --> WithA
    BalB --> WithB
    BalC --> WithC
    
    WithA --> Done1
    WithB --> Done2
    WithC --> Done3
    
    classDef userClass fill:#3b82f6,stroke:#1e40af,color:#fff,stroke-width:3px,font-size:14px
    classDef depositClass fill:#8b5cf6,stroke:#6d28d9,color:#fff,stroke-width:3px,font-size:14px
    classDef intentClass fill:#ec4899,stroke:#be185d,color:#fff,stroke-width:3px,font-size:14px
    classDef waitClass fill:#f59e0b,stroke:#d97706,color:#fff,stroke-width:3px,font-size:14px
    classDef execClass fill:#10b981,stroke:#059669,color:#fff,stroke-width:3px,font-size:14px
    classDef resultClass fill:#06b6d4,stroke:#0891b2,color:#fff,stroke-width:3px,font-size:14px
    classDef finalClass fill:#14b8a6,stroke:#0d9488,color:#fff,stroke-width:3px,font-size:14px
    
    class Alice,Bob,Carol,Keeper,Done1,Done2,Done3 userClass
    class DepA,DepB,DepC depositClass
    class IntentA,IntentB,IntentC intentClass
    class Batch24,Lock,Drand waitClass
    class Decrypt,PriceA,PriceB,PriceC,SwapA,SwapB,SwapC execClass
    class BalA,BalB,BalC resultClass
    class WithA,WithB,WithC finalClass
```

## Timeline Summary

| Time | Event | Details |
|------|-------|---------|
| **Before 7200** | Deposits | Alice: 1 ETH, Bob: 2000 USDC, Carol: 0.5 ETH |
| **7260** | Alice Intent | Sell 1 ETH, bounds: $1950-$2050 |
| **7380** | Bob Intent | Buy ETH with 2000 USDC, bounds: $1900-$2050 |
| **7440** | Carol Intent | Sell 0.5 ETH, bounds: $1980-$2020 |
| **7500** | Batch Closes | Batch #24 locked, 3 intents encrypted |
| **7560** | Unlock Time | Drand Round #12345 published |
| **7575** | Execution | Keeper decrypts + executes all swaps |
| **After 7575** | Withdrawals | Users withdraw resulting tokens |

## Key Insights

**🎲 Randomness Impact:**
- **Alice**: Got unlucky (-1.8%), sold at $1964 instead of market $2000
- **Bob**: Got lucky (+0.7%), bought at $2014 instead of market $2000
- **Carol**: Hit max bound, sold at $2020 (random was higher but clamped)

**🔒 Privacy:**
- All intents XOR encrypted during collection (7200-7500)
- Nobody knew amounts or directions until 7560
- Market price: $2000, but execution prices varied: $1964, $2014, $2020

**🛡️ MEV Protection:**
- Random ±1% makes front-running unprofitable
- All swaps executed atomically in one transaction
- User bounds provide slippage protection

**💰 Economics:**
- Each user paid: 0.001 ETH submission fee
- Total fees: 0.003 ETH
- Keeper reward: 0.0015 ETH (50%)
- Protocol keeps: 0.0015 ETH (50%)
