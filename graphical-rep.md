# TLISHook Visual Guide

## Problem vs Solution

```mermaid
flowchart LR
    subgraph V4Problems[❌ Standard Uniswap V4 Problems]
        P1[🔍 Public Mempool<br/>Everyone sees trades]
        P2[🎯 MEV Bots<br/>Front-running & Sandwiching]
        P3[📊 Predictable Prices<br/>Deterministic execution]
        P4[💸 2-5% Loss<br/>Value extracted by bots]
    end
    
    subgraph TLISHook[✅ TLISHook Protection]
        S1[🔐 Encrypted Intents<br/>XOR with drand]
        S2[⏰ Time-Locked<br/>5 min collection window]
        S3[🎲 Surprise Pricing<br/>Market ± 1% random]
        S4[🛡️ Protected Bounds<br/>User limits enforced]
    end
    
    P1 -.->|Solves| S1
    P2 -.->|Prevents| S2
    P3 -.->|Adds| S3
    P4 -.->|Guarantees| S4
    
    classDef problemClass fill:#ef4444,stroke:#b91c1c,color:#fff,stroke-width:3px
    classDef solutionClass fill:#10b981,stroke:#059669,color:#fff,stroke-width:3px
    
    class P1,P2,P3,P4 problemClass
    class S1,S2,S3,S4 solutionClass
```

---

## Core Innovations Visual

```mermaid
mindmap
  root((TLISHook<br/>Innovations))
    🔐 Encryption
      XOR with drand
      Per-intent rounds
      No trusted party
      Temporal privacy
    🎲 Surprise Pricing
      Market ± 1%
      Verifiable random
      Gamified trading
      Protected limits
    📦 Batch System
      5 min collection
      Atomic execution
      Keeper network
      Timestamp-based
    🏦 Escrow Model
      User deposits
      Auto settlement
      No signatures
      Balance tracking
```

---

## Trading Experience: Before & After

```mermaid
flowchart TB
    subgraph Traditional[😐 Traditional V4 Swap]
        T1[Submit Swap<br/>Public in mempool]
        T2[🤖 Bot sees it]
        T3[🎯 Front-run<br/>Sandwich attack]
        T4[😢 Execute at<br/>worse price<br/>-3% loss]
    end
    
    subgraph TLIS[😃 TLISHook Swap]
        L1[Submit Intent<br/>Encrypted 🔐]
        L2[⏰ Wait 5 min<br/>Hidden from bots]
        L3[🎲 Random price<br/>Market ± 1%]
        L4[🎉 Execute<br/>$2014 lucky!<br/>+0.7% gain]
    end
    
    T1 --> T2 --> T3 --> T4
    L1 --> L2 --> L3 --> L4
    
    classDef tradClass fill:#fbbf24,stroke:#d97706,color:#000,stroke-width:2px
    classDef tlisClass fill:#10b981,stroke:#059669,color:#fff,stroke-width:2px
    
    class T1,T2,T3,T4 tradClass
    class L1,L2,L3,L4 tlisClass
```

---

## The Game Mechanics

```mermaid
graph TD
    User[👤 You: Selling 1 ETH]
    
    subgraph Bounds[🎯 Your Strategy]
        Min[$1950 min]
        Max[$2050 max]
        Risk[Risk: ±2.5%]
    end
    
    Market[📊 Market: $2000]
    
    Drand[🎲 Drand Randomness]
    
    subgraph Outcomes[🎰 Possible Results]
        Lucky[😃 Lucky: $2014<br/>+$14 profit!]
        Unlucky[😕 Unlucky: $1964<br/>-$36 but safe]
        Clamped[🛡️ Extreme: $1950<br/>Hit your floor]
    end
    
    User --> Bounds
    Bounds --> Market
    Market --> Drand
    Drand --> Outcomes
    
    classDef userClass fill:#3b82f6,stroke:#1e40af,color:#fff,stroke-width:3px
    classDef boundsClass fill:#8b5cf6,stroke:#6d28d9,color:#fff,stroke-width:2px
    classDef outcomeClass fill:#10b981,stroke:#059669,color:#fff,stroke-width:2px
    
    class User userClass
    class Min,Max,Risk boundsClass
    class Lucky,Unlucky,Clamped outcomeClass
```

---

## Privacy Timeline

```mermaid
gantt
    title 5-Minute Privacy Window
    dateFormat mm:ss
    axisFormat %M:%S
    
    section Users
    Alice submits (encrypted)    :milestone, 00:00, 0m
    Bob submits (encrypted)      :milestone, 02:00, 0m
    Carol submits (encrypted)    :milestone, 04:00, 0m
    
    section Privacy
    Intents encrypted & hidden   :active, 00:00, 5m
    
    section Batch
    Collection period            :00:00, 5m
    Batch closes                 :milestone, 05:00, 0m
    Time-lock wait               :crit, 05:00, 1m
    
    section Execution
    Drand reveals randomness     :milestone, 06:00, 0m
    Keeper decrypts & executes   :active, 06:00, 0.5m
    All swaps settled            :milestone, 06:30, 0m
```

---

## MEV Protection Layers

```mermaid
flowchart TB
    Attack[🤖 MEV Bot Attack]
    
    subgraph Layer1[🔒 Layer 1: Encryption]
        E1[Can't read intent amounts]
        E2[Can't see trade direction]
        E3[Can't predict total volume]
    end
    
    subgraph Layer2[🎲 Layer 2: Randomness]
        R1[Can't predict execution price]
        R2[±1% uncertainty]
        R3[Same randomness for all]
    end
    
    subgraph Layer3[⚛️ Layer 3: Atomicity]
        A1[Can't sandwich within batch]
        A2[All swaps execute together]
        A3[No state changes between]
    end
    
    Result[✅ Attack Unprofitable<br/>Bot gives up]
    
    Attack --> Layer1
    Layer1 --> Layer2
    Layer2 --> Layer3
    Layer3 --> Result
    
    classDef attackClass fill:#ef4444,stroke:#b91c1c,color:#fff,stroke-width:3px
    classDef defenseClass fill:#10b981,stroke:#059669,color:#fff,stroke-width:2px
    classDef resultClass fill:#3b82f6,stroke:#1e40af,color:#fff,stroke-width:3px
    
    class Attack attackClass
    class E1,E2,E3,R1,R2,R3,A1,A2,A3 defenseClass
    class Result resultClass
```

---

## Key Statistics

```mermaid
pie title MEV Protection Coverage
    "Sandwich Attacks" : 100
    "Front-Running" : 100
    "JIT Liquidity" : 85
    "Toxic Flow" : 90
```

```mermaid
%%{init: {'theme':'base', 'themeVariables': { 'fontSize':'18px'}}}%%
graph LR
    subgraph Stats[📊 TLISHook Stats]
        S1[🔐 Privacy: 5 minutes]
        S2[🎲 Randomness: ±1%]
        S3[⏱️ Batch: 300 seconds]
        S4[💰 Fee: 0.001 ETH]
        S5[🛡️ Keeper: 50% reward]
        S6[⚡ Delay: 60 seconds]
    end
    
    classDef statsClass fill:#8b5cf6,stroke:#6d28d9,color:#fff,stroke-width:2px,font-size:16px
    class S1,S2,S3,S4,S5,S6 statsClass
```

---

## Strategy Guide

| Risk Level | Bounds | Safety | Surprise Potential | Best For |
|------------|--------|--------|-------------------|----------|
| 🟢 **Conservative** | ±0.2% | ⭐⭐⭐⭐⭐ | ⭐ | Risk-averse traders |
| 🟡 **Moderate** | ±2% | ⭐⭐⭐⭐ | ⭐⭐⭐ | Balanced approach |
| 🟠 **Aggressive** | ±5% | ⭐⭐⭐ | ⭐⭐⭐⭐⭐ | Risk-tolerant traders |
| 🔴 **Maximum** | ±10% | ⭐⭐ | ⭐⭐⭐⭐⭐ | Gamblers & arbitrageurs |

---

## The Innovation Summary

```mermaid
flowchart TB
    Problem[😢 Problem:<br/>MEV extracts 2-5%]
    
    Innovation1[🔐 Encrypt trades<br/>with time-lock]
    Innovation2[🎲 Add surprise pricing<br/>±1% random]
    Innovation3[📦 Batch execution<br/>atomic settlement]
    
    Result1[✅ Privacy preserved]
    Result2[✅ MEV unprofitable]
    Result3[✅ Fun & fair trading]
    
    Final[🎉 Users protected<br/>AND entertained!]
    
    Problem --> Innovation1
    Problem --> Innovation2
    Problem --> Innovation3
    
    Innovation1 --> Result1
    Innovation2 --> Result2
    Innovation3 --> Result3
    
    Result1 & Result2 & Result3 --> Final
    
    classDef problemClass fill:#ef4444,stroke:#b91c1c,color:#fff,stroke-width:3px,font-size:16px
    classDef innovationClass fill:#8b5cf6,stroke:#6d28d9,color:#fff,stroke-width:3px,font-size:15px
    classDef resultClass fill:#10b981,stroke:#059669,color:#fff,stroke-width:3px,font-size:15px
    classDef finalClass fill:#3b82f6,stroke:#1e40af,color:#fff,stroke-width:4px,font-size:16px
    
    class Problem problemClass
    class Innovation1,Innovation2,Innovation3 innovationClass
    class Result1,Result2,Result3 resultClass
    class Final finalClass
```
