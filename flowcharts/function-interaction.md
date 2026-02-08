# TLISHook Function Flow

## Complete Hook Flow

```mermaid
sequenceDiagram
    participant User
    participant TLISHook
    participant PoolManager
    participant DrandOracle
    participant Keeper

    User->>TLISHook: depositTokens(currency, amount)
    TLISHook->>TLISHook: s_userBalances[user][currency] += amount
    
    User->>TLISHook: submitIntent(poolKey, encryptedData, batchId)
    TLISHook->>TLISHook: Calculate batchId & unlockTime
    TLISHook->>DrandOracle: getRoundAt(unlockTime)
    DrandOracle-->>TLISHook: drandRound
    TLISHook->>TLISHook: Store encrypted intent
    
    Note over User,TLISHook: 5 minute collection window<br/>Intents encrypted & hidden
    
    Keeper->>TLISHook: executeBatch(poolId, batchId)
    
    TLISHook->>TLISHook: Validate batch ready & keeper bonded
    
    loop For each intent
        TLISHook->>DrandOracle: getRandomness(drandRound)
        DrandOracle-->>TLISHook: randomness
        TLISHook->>TLISHook: Decrypt intent (XOR)
    end
    
    TLISHook->>PoolManager: unlock(callbackData)
    
    PoolManager->>TLISHook: unlockCallback()
    
    loop For each decrypted intent
        TLISHook->>TLISHook: Calculate surprise price<br/>(market ± 1% random)
        TLISHook->>PoolManager: swap(key, params, "")
        PoolManager-->>TLISHook: BalanceDelta
        
        alt Hook pays token to pool
            TLISHook->>TLISHook: s_userBalances[user][token] -= amount
            TLISHook->>PoolManager: settle()
        else Pool pays token to hook
            TLISHook->>PoolManager: take()
            TLISHook->>TLISHook: s_userBalances[user][token] += amount
        end
    end
    
    TLISHook-->>PoolManager: unlockCallback complete
    PoolManager-->>TLISHook: unlock complete
    
    TLISHook->>TLISHook: Mark batch executed
    TLISHook->>TLISHook: Reward keeper (50% of fees)
    
    TLISHook-->>Keeper: Batch executed ✅
    
    User->>TLISHook: withdrawTokens(currency, amount)
    TLISHook->>User: Transfer tokens
    TLISHook-->>User: Withdrawal complete
```
