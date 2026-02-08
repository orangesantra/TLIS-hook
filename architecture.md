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