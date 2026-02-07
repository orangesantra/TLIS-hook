// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {BaseHook} from "lib/v4-periphery/src/utils/BaseHook.sol";
import {Hooks} from "lib/v4-periphery/lib/v4-core/src/libraries/Hooks.sol";
import {IPoolManager} from "lib/v4-periphery/lib/v4-core/src/interfaces/IPoolManager.sol";
import {IUnlockCallback} from "lib/v4-periphery/lib/v4-core/src/interfaces/callback/IUnlockCallback.sol";
import {PoolKey} from "lib/v4-periphery/lib/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "lib/v4-periphery/lib/v4-core/src/types/PoolId.sol";
import {BalanceDelta} from "lib/v4-periphery/lib/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "lib/v4-periphery/lib/v4-core/src/types/BeforeSwapDelta.sol";
import {Currency, CurrencyLibrary} from "lib/v4-periphery/lib/v4-core/src/types/Currency.sol";
import {SwapParams} from "lib/v4-periphery/lib/v4-core/src/types/PoolOperation.sol";
import {CurrencySettler} from "lib/v4-periphery/lib/v4-core/test/utils/CurrencySettler.sol";
import {StateLibrary} from "lib/v4-periphery/lib/v4-core/src/libraries/StateLibrary.sol";
import {IERC20} from "lib/v4-periphery/lib/v4-core/lib/openzeppelin-contracts/contracts/token/ERC20/IERC20.sol";

interface IDrandOracle {
    function getRandomness(uint256 round) external view returns (bytes32);
    function isAvailable(uint256 round) external view returns (bool);
    function getCurrentRound() external view returns (uint256);
    function getRoundAt(uint256 timestamp) external view returns (uint256);
}

/**
 * @title TLISHook - Time-Locked Intent Settlement Hook
 * @author Privacy Hook Team
 * @notice Implements batch-based privacy-preserving swap execution using time-locked intents
 * @dev Collects encrypted swap intents in batches and executes them after a time delay to prevent MEV
 * 
 * HOW IT WORKS:
 * 1. Users deposit tokens into the hook via depositTokens()
 * 2. Users submit encrypted intents via submitIntent() (pays small fee)
 * 3. Intents are batched for 5 minutes, then locked
 * 4. After 1-minute delay, keepers can execute batches via executeBatch()
 * 5. Hook decrypts intents using drand randomness
 * 6. Hook calculates "surprise price" (market ±1%) for each intent
 * 7. Hook executes swaps using poolManager.swap() within unlock callback
 * 8. Hook settles using its own balance (debits user deposits, credits outputs)
 * 9. Users can withdraw resulting tokens via withdrawTokens()
 */
contract TLISHook is BaseHook, IUnlockCallback {
    using PoolIdLibrary for PoolKey;
    using CurrencyLibrary for Currency;
    using CurrencySettler for Currency;
    using StateLibrary for IPoolManager;

    // -----------------------------------------------
    // Structs & Types
    // -----------------------------------------------

    /**
     * @notice Represents a user's encrypted trading intent
     */
    struct Intent {
        address submitter;           // User who submitted the intent
        bytes encryptedData;         // Encrypted swap parameters
        uint256 timestamp;           // Submission timestamp
        bool executed;               // Whether intent has been executed
        bytes32 intentHash;          // Hash of intent for verification
        uint256 drandRound;          // drand round for time-lock decryption (0 if not using drand)
    }

    /**
     * @notice Represents a batch of intents
     */
    struct Batch {
        uint256 batchId;             // Unique batch identifier
        uint256 startTime;           // Batch start timestamp
        uint256 endTime;             // Batch end timestamp (when intents can be revealed)
        uint256 unlockTime;          // Time when batch can be executed
        Intent[] intents;            // Array of intents in this batch
        bool executed;               // Whether batch has been executed
        address executor;            // Address that executed the batch
        uint256 totalIntents;        // Total number of intents submitted
        PoolKey poolKey;             // Pool key for this batch
    }

    /**
     * @notice Decrypted swap parameters after time-lock expires
     */
    struct DecryptedIntent {
        address submitter;
        bool zeroForOne;             // Swap direction
        int256 amountSpecified;      // Amount to swap
        uint160 minSqrtPriceX96;     // Minimum acceptable price (worst case)
        uint160 maxSqrtPriceX96;     // Maximum acceptable price (best case)
        uint256 minAmountOut;        // Minimum amount out for slippage protection
        uint256 drandRound;          // drand round for surprise price calculation
    }

    // -----------------------------------------------
    // State Variables
    // -----------------------------------------------

    // Batch configuration
    uint256 public constant c_batchDuration = 5 minutes;
    uint256 public constant c_executionDelay = 1 minutes; // Additional delay after batch closes
    
    // Batch storage
    mapping(uint256 => Batch) public s_batches;
    uint256 public s_currentBatchId;
    
    // Pool-specific batch tracking
    mapping(PoolId => uint256) public s_poolCurrentBatch;
    mapping(PoolId => mapping(uint256 => Batch)) public s_poolBatches;
    
    // Intent tracking
    mapping(bytes32 => bool) public s_intentExists;
    mapping(address => uint256) public s_userIntentCount;
    
    // Keeper/executor management
    mapping(address => uint256) public s_keeperBonds;
    uint256 public constant c_minKeeperBond = 0.001 ether;
    
    // Fee collection
    mapping(address => uint256) public s_collectedFees;
    uint256 public constant c_batchFee = 0.001 ether; // Fee per intent submission
    
    // Statistics
    mapping(PoolId => uint256) public s_totalBatchesExecuted;
    mapping(PoolId => uint256) public s_totalIntentsProcessed;
    
    // Temporary storage for unlock callback (using transient pattern)
    PoolKey private s_tempPoolKey;
    bytes private s_tempExecutionData;
    
    // drand integration
    IDrandOracle public s_drandOracle;
    bool public s_useDrandEncryption;
    
    // User token balances (deposits for intents)
    mapping(address => mapping(Currency => uint256)) public s_userBalances;

    // -----------------------------------------------
    // Events
    // -----------------------------------------------

    event IntentSubmitted(
        address indexed submitter,
        uint256 indexed batchId,
        bytes32 intentHash,
        uint256 timestamp
    );

    event BatchCreated(
        uint256 indexed batchId,
        PoolId indexed poolId,
        uint256 startTime,
        uint256 endTime
    );

    event BatchExecuted(
        uint256 indexed batchId,
        PoolId indexed poolId,
        address indexed executor,
        uint256 intentsExecuted,
        uint256 timestamp
    );

    event IntentExecuted(
        bytes32 indexed intentHash,
        address indexed submitter,
        bool success
    );
    
    event SwapExecutionFailed(
        bytes32 indexed intentHash,
        address indexed submitter,
        string reason
    );

    event KeeperRegistered(
        address indexed keeper,
        uint256 bondAmount
    );

    event KeeperBondWithdrawn(
        address indexed keeper,
        uint256 amount
    );
    
    event TokensDeposited(
        address indexed user,
        Currency indexed currency,
        uint256 amount
    );
    
    event TokensWithdrawn(
        address indexed user,
        Currency indexed currency,
        uint256 amount
    );

    // -----------------------------------------------
    // Errors
    // -----------------------------------------------

    error BatchNotReady();
    error BatchAlreadyExecuted();
    error InvalidIntent();
    error InsufficientFee();
    error NotKeeper();
    error KeeperBondTooLow();
    error IntentAlreadyExists();
    error BatchStillActive();
    error SlippageExceeded();
    error InvalidEncryptedData();
    error PoolKeyMismatch();
    error InsufficientBalance();
    error TransferFailed();

    // -----------------------------------------------
    // Constructor
    // -----------------------------------------------

    constructor(
        IPoolManager _poolManager,
        address _drandOracle
    ) BaseHook(_poolManager) {
        if (_drandOracle != address(0)) {
            s_drandOracle = IDrandOracle(_drandOracle);
            s_useDrandEncryption = true;
        }
    }

    // -----------------------------------------------
    // Hook Permissions
    // -----------------------------------------------

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    // -----------------------------------------------
    // Token Management
    // -----------------------------------------------
    
    /**
     * @notice Deposit tokens to fund future intents
     * @param currency The currency to deposit
     * @param amount Amount to deposit
     */
    function depositTokens(Currency currency, uint256 amount) external {
        require(amount > 0, "Amount must be > 0");
        
        // Transfer tokens from user to hook
        bool success = IERC20(Currency.unwrap(currency)).transferFrom(
            msg.sender,
            address(this),
            amount
        );
        if (!success) revert TransferFailed();
        
        s_userBalances[msg.sender][currency] += amount;
        
        emit TokensDeposited(msg.sender, currency, amount);
    }
    
    /**
     * @notice Withdraw unused tokens
     * @param currency The currency to withdraw
     * @param amount Amount to withdraw
     */
    function withdrawTokens(Currency currency, uint256 amount) external {
        if (s_userBalances[msg.sender][currency] < amount) revert InsufficientBalance();
        
        s_userBalances[msg.sender][currency] -= amount;
        
        bool success = IERC20(Currency.unwrap(currency)).transfer(
            msg.sender,
            amount
        );
        if (!success) revert TransferFailed();
        
        emit TokensWithdrawn(msg.sender, currency, amount);
    }
    
    /**
     * @notice Check user's deposited balance
     * @param user User address
     * @param currency Currency to check
     * @return User's balance
     */
    function getUserBalance(address user, Currency currency) external view returns (uint256) {
        return s_userBalances[user][currency];
    }

    // -----------------------------------------------
    // Intent Submission
    // -----------------------------------------------

    /**
     * @notice Submit an encrypted trading intent to the current batch
     * @dev Users must have deposited sufficient tokens first via depositTokens()
     * @param poolKey The pool key for the intended swap
     * @param encryptedData Encrypted swap parameters
     * @return intentHash Hash of the submitted intent
     */
    function submitIntent(
        PoolKey calldata poolKey,
        bytes calldata encryptedData,
        uint256 targetBatchId
    ) external payable returns (bytes32 intentHash) {
        // Validate fee payment
        if (msg.value < c_batchFee) revert InsufficientFee();

        PoolId poolId = poolKey.toId();
        uint256 currentBatchId = getCurrentBatchId(poolId);
        
        // Validate target batch is reasonable (current, next, or one after)
        if (targetBatchId < currentBatchId || targetBatchId > currentBatchId + 2) {
            revert InvalidIntent();
        }
        
        uint256 batchId = targetBatchId;

        // Create intent hash
        intentHash = keccak256(abi.encodePacked(
            msg.sender,
            encryptedData,
            block.timestamp,
            batchId
        ));

        // Prevent duplicate intents
        if (s_intentExists[intentHash]) revert IntentAlreadyExists();

        // Get or create batch
        Batch storage batch = s_poolBatches[poolId][batchId];
        if (batch.startTime == 0) {
            _createNewBatch(poolId, batchId, poolKey);
            batch = s_poolBatches[poolId][batchId];
        } else {
            // Verify poolKey matches existing batch to prevent user errors
            if (keccak256(abi.encode(poolKey)) != keccak256(abi.encode(batch.poolKey))) {
                revert PoolKeyMismatch();
            }
        }

        // Calculate drand round for decryption (if using drand)
        uint256 drandRound = 0;
        if (s_useDrandEncryption && address(s_drandOracle) != address(0)) {
            // Get batch unlock time
            uint256 unlockTime = ((batchId + 1) * c_batchDuration) + c_executionDelay;
            drandRound = s_drandOracle.getRoundAt(unlockTime);
        }
        
        // Create and store intent
        Intent memory intent = Intent({
            submitter: msg.sender,
            encryptedData: encryptedData,
            timestamp: block.timestamp,
            executed: false,
            intentHash: intentHash,
            drandRound: drandRound
        });

        batch.intents.push(intent);
        batch.totalIntents++;
        
        s_intentExists[intentHash] = true;
        s_userIntentCount[msg.sender]++;

        // Collect fee
        s_collectedFees[address(this)] += msg.value;

        emit IntentSubmitted(msg.sender, batchId, intentHash, block.timestamp);

        return intentHash;
    }

    // -----------------------------------------------
    // Hook Implementation
    // -----------------------------------------------

    /**
     * @notice Called before a swap - checks if we should delay for batch processing
     */
    function _beforeSwap(
        address,
        PoolKey calldata key,
        SwapParams calldata,
        bytes calldata hookData
    ) internal override returns (bytes4, BeforeSwapDelta, uint24) {
        PoolId poolId = key.toId();
        
        // Check if there are pending batches to execute
        uint256 currentBatch = getCurrentBatchId(poolId);
        if (currentBatch > 0) {
            _tryExecutePendingBatches(poolId, currentBatch);
        }

        // If this is a direct swap (not from batch execution), it proceeds normally
        // In production, you might want to force all swaps through the intent system
        
        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    /**
     * @notice Called after a swap - updates statistics
     */
    function _afterSwap(
        address,
        PoolKey calldata key,
        SwapParams calldata,
        BalanceDelta,
        bytes calldata
    ) internal override returns (bytes4, int128) {
        // Update pool statistics
        PoolId poolId = key.toId();
        
        return (BaseHook.afterSwap.selector, 0);
    }

    // -----------------------------------------------
    // Batch Execution
    // -----------------------------------------------

    /**
     * @notice Execute a batch of intents once time-lock expires
     * @param poolId The pool ID
     * @param batchId The batch ID to execute
     */
    function executeBatch(
        PoolId poolId,
        uint256 batchId
    ) external {
        Batch storage batch = s_poolBatches[poolId][batchId];

        // Validation checks
        if (batch.executed) revert BatchAlreadyExecuted();
        if (block.timestamp < batch.unlockTime) revert BatchNotReady();
        if (batch.totalIntents == 0) revert InvalidIntent();

        // Keeper priority window (first minute after unlock)
        if (block.timestamp < batch.unlockTime + 1 minutes) {
            if (s_keeperBonds[msg.sender] == 0) revert NotKeeper();
        }

        // Mark as executed
        batch.executed = true;
        batch.executor = msg.sender;

        // Execute intents: decrypt and execute actual swaps with surprise pricing
        uint256 successfulExecutions = _executeBatchIntents(poolId, batchId);

        // Update statistics
        s_totalBatchesExecuted[poolId]++;
        s_totalIntentsProcessed[poolId] += successfulExecutions;

        // Reward executor
        _rewardExecutor(msg.sender, successfulExecutions);

        emit BatchExecuted(
            batchId,
            poolId,
            msg.sender,
            successfulExecutions,
            block.timestamp
        );
    }

    /**
     * @notice Internal function to execute intents in a batch
     * @dev Decrypts intents and executes swaps via PoolManager
     */
    function _executeBatchIntents(
        PoolId poolId,
        uint256 batchId
    ) internal returns (uint256 successCount) {
        Batch storage batch = s_poolBatches[poolId][batchId];
        
        // Decode all intents first
        DecryptedIntent[] memory decryptedIntents = new DecryptedIntent[](batch.intents.length);
        uint256 validIntentCount = 0;
        
        for (uint256 i = 0; i < batch.intents.length; i++) {
            Intent storage intent = batch.intents[i];
            
            if (!intent.executed) {
                try this.decryptIntent(intent.encryptedData, intent.submitter, intent.drandRound) returns (DecryptedIntent memory decrypted) {
                    decryptedIntents[validIntentCount] = decrypted;
                    validIntentCount++;
                } catch {
                    intent.executed = true;
                    emit SwapExecutionFailed(intent.intentHash, intent.submitter, "Decryption failed");
                }
            }
        }
        
        // Resize array to actual valid intents
        DecryptedIntent[] memory validIntents = new DecryptedIntent[](validIntentCount);
        for (uint256 i = 0; i < validIntentCount; i++) {
            validIntents[i] = decryptedIntents[i];
        }
        
        // Execute swaps via PoolManager unlock
        if (validIntentCount > 0) {
            // Store temp data for callback
            s_tempPoolKey = batch.poolKey;
            s_tempExecutionData = abi.encode(validIntents);
            
            try poolManager.unlock(abi.encode(batchId, poolId)) {
                // Mark intents as executed
                uint256 intentIndex = 0;
                for (uint256 i = 0; i < batch.intents.length; i++) {
                    Intent storage intent = batch.intents[i];
                    if (!intent.executed) {
                        intent.executed = true;
                        emit IntentExecuted(intent.intentHash, intent.submitter, true);
                        successCount++;
                        intentIndex++;
                        if (intentIndex >= validIntentCount) break;
                    }
                }
            } catch {
                // Mark failed intents
                for (uint256 i = 0; i < batch.intents.length; i++) {
                    Intent storage intent = batch.intents[i];
                    if (!intent.executed) {
                        intent.executed = true;
                        emit SwapExecutionFailed(intent.intentHash, intent.submitter, "Swap execution failed");
                    }
                }
            }
            
            // Clean up temp storage
            delete s_tempPoolKey;
            delete s_tempExecutionData;
        }
        
        return successCount;
    }
    
    /**
     * @notice Decrypt an encrypted intent using drand
     * @param encryptedData The encrypted intent data
     * @param submitter The intent submitter address
     * @param drandRound The drand round for decryption
     * @return Decrypted intent parameters
     */
    function decryptIntent(
        bytes calldata encryptedData,
        address submitter,
        uint256 drandRound
    ) external view returns (DecryptedIntent memory) {
        bytes memory decrypted;
        
        // Use drand decryption if enabled and round is available
        if (s_useDrandEncryption && drandRound > 0 && address(s_drandOracle) != address(0)) {
            bytes32 drandRandomness = s_drandOracle.getRandomness(drandRound);
            
            // Only decrypt if randomness is available, otherwise use plain data
            if (drandRandomness != bytes32(0)) {
                decrypted = _xorDecrypt(encryptedData, drandRandomness);
            } else {
                // Randomness not available yet, assume plain data
                decrypted = encryptedData;
            }
        } else {
            // Fallback: assume data is ABI-encoded (not encrypted)
            decrypted = encryptedData;
        }
        
        // Decode decrypted data
        try this._decodeIntent(decrypted) returns (
            bool zeroForOne,
            int256 amountSpecified,
            uint160 minSqrtPriceX96,
            uint160 maxSqrtPriceX96,
            uint256 minAmountOut
        ) {
            return DecryptedIntent({
                submitter: submitter,
                zeroForOne: zeroForOne,
                amountSpecified: amountSpecified,
                minSqrtPriceX96: minSqrtPriceX96,
                maxSqrtPriceX96: maxSqrtPriceX96,
                minAmountOut: minAmountOut,
                drandRound: drandRound
            });
        } catch {
            revert InvalidEncryptedData();
        }
    }
    
    /**
     * @notice Internal decode function
     */
    function _decodeIntent(bytes calldata data) external pure returns (
        bool zeroForOne,
        int256 amountSpecified,
        uint160 minSqrtPriceX96,
        uint160 maxSqrtPriceX96,
        uint256 minAmountOut
    ) {
        return abi.decode(data, (bool, int256, uint160, uint160, uint256));
    }
    
    /**
     * @notice Unlock callback - executes swaps for all intents in batch
     * @param data Encoded batch ID and pool ID
     */
    function unlockCallback(bytes calldata data) external override returns (bytes memory) {
        require(msg.sender == address(poolManager), "Only pool manager");
        
        // Decode temp execution data
        DecryptedIntent[] memory intents = abi.decode(s_tempExecutionData, (DecryptedIntent[]));
        PoolKey memory key = s_tempPoolKey;
        
        // Execute each intent
        for (uint256 i = 0; i < intents.length; i++) {
            DecryptedIntent memory intent = intents[i];
            
            // Get the drand round for this intent
            uint256 drandRound = intent.drandRound;
            
            try this._executeSwap(key, intent, drandRound) {
                // Swap succeeded
            } catch Error(string memory reason) {
                // Log failure but continue with other intents
                emit SwapExecutionFailed(
                    keccak256(abi.encodePacked(intent.submitter, i)),
                    intent.submitter,
                    reason
                );
            } catch {
                // Unknown error
                emit SwapExecutionFailed(
                    keccak256(abi.encodePacked(intent.submitter, i)),
                    intent.submitter,
                    "Unknown error"
                );
            }
        }
        
        return "";
    }
    
    /**
     * @notice Execute a single swap with surprise price
     * @dev Uses drand randomness to determine execution price within user bounds
     * @param key Pool key
     * @param intent Decrypted intent to execute
     * @param drandRound The pre-committed drand round for randomness
     */
    function _executeSwap(
        PoolKey memory key,
        DecryptedIntent memory intent,
        uint256 drandRound
    ) external {
        require(msg.sender == address(this), "Only self");
        
        // Calculate surprise price using drand randomness, market price, and user bounds
        uint160 surprisePrice = _calculateSurprisePrice(
            intent.minSqrtPriceX96,
            intent.maxSqrtPriceX96,
            drandRound,
            key
        );
        
        // Execute swap at surprise price
        BalanceDelta delta = poolManager.swap(
            key,
            SwapParams({
                zeroForOne: intent.zeroForOne,
                amountSpecified: intent.amountSpecified,
                sqrtPriceLimitX96: surprisePrice
            }),
            ""
        );
        
        // Check slippage
        int128 amountOut = intent.zeroForOne ? delta.amount1() : delta.amount0();
        if (amountOut < 0 && uint256(uint128(-amountOut)) < intent.minAmountOut) {
            revert SlippageExceeded();
        }
        
        // Settle currencies using hook's balance and user deposits
        if (delta.amount0() < 0) {
            // Hook needs to pay currency0 to pool
            uint256 amount = uint256(uint128(-delta.amount0()));
            if (s_userBalances[intent.submitter][key.currency0] < amount) {
                revert InsufficientBalance();
            }
            s_userBalances[intent.submitter][key.currency0] -= amount;
            key.currency0.settle(poolManager, address(this), amount, false);
        }
        if (delta.amount1() < 0) {
            // Hook needs to pay currency1 to pool
            uint256 amount = uint256(uint128(-delta.amount1()));
            if (s_userBalances[intent.submitter][key.currency1] < amount) {
                revert InsufficientBalance();
            }
            s_userBalances[intent.submitter][key.currency1] -= amount;
            key.currency1.settle(poolManager, address(this), amount, false);
        }
        if (delta.amount0() > 0) {
            // Hook receives currency0 from pool and credits user
            uint256 amount = uint256(uint128(delta.amount0()));
            key.currency0.take(poolManager, address(this), amount, false);
            s_userBalances[intent.submitter][key.currency0] += amount;
        }
        if (delta.amount1() > 0) {
            // Hook receives currency1 from pool and credits user
            uint256 amount = uint256(uint128(delta.amount1()));
            key.currency1.take(poolManager, address(this), amount, false);
            s_userBalances[intent.submitter][key.currency1] += amount;
        }
    }

    /**
     * @notice Try to execute any pending batches that are ready
     */
    function _tryExecutePendingBatches(PoolId poolId, uint256 currentBatch) internal {
        // Check previous batch
        if (currentBatch > 0) {
            Batch storage prevBatch = s_poolBatches[poolId][currentBatch - 1];
            if (!prevBatch.executed && block.timestamp >= prevBatch.unlockTime) {
                // Auto-execute if past deadline
                if (block.timestamp >= prevBatch.unlockTime + 2 minutes) {
                    prevBatch.executed = true;
                    _executeBatchIntents(poolId, currentBatch - 1);
                }
            }
        }
    }

    // -----------------------------------------------
    // Keeper Management
    // -----------------------------------------------

    /**
     * @notice Register as a keeper by posting bond
     */
    function registerKeeper() external payable {
        if (msg.value < c_minKeeperBond) revert KeeperBondTooLow();
        
        s_keeperBonds[msg.sender] += msg.value;
        
        emit KeeperRegistered(msg.sender, msg.value);
    }

    /**
     * @notice Withdraw keeper bond
     */
    function withdrawKeeperBond() external {
        uint256 bond = s_keeperBonds[msg.sender];
        require(bond > 0, "No bond to withdraw");
        
        s_keeperBonds[msg.sender] = 0;
        payable(msg.sender).transfer(bond);
        
        emit KeeperBondWithdrawn(msg.sender, bond);
    }

    /**
     * @notice Reward executor for processing batch
     */
    function _rewardExecutor(address executor, uint256 intentsExecuted) internal {
        // Calculate reward based on intents processed
        uint256 reward = intentsExecuted * c_batchFee / 2; // 50% of fees
        
        if (reward > 0 && reward <= s_collectedFees[address(this)]) {
            s_collectedFees[address(this)] -= reward;
            s_collectedFees[executor] += reward;
        }
    }

    /**
     * @notice Claim collected fees
     */
    function claimFees() external {
        uint256 fees = s_collectedFees[msg.sender];
        require(fees > 0, "No fees to claim");
        
        s_collectedFees[msg.sender] = 0;
        payable(msg.sender).transfer(fees);
    }

    // -----------------------------------------------
    // Helper Functions
    // -----------------------------------------------

    /**
     * @notice Get current batch ID for a pool
     */
    function getCurrentBatchId(PoolId poolId) public view returns (uint256) {
        return block.timestamp / c_batchDuration;
    }

    /**
     * @notice Create a new batch for a pool
     */
    function _createNewBatch(PoolId poolId, uint256 batchId, PoolKey calldata poolKey) internal {
        uint256 startTime = batchId * c_batchDuration;
        uint256 endTime = startTime + c_batchDuration;
        uint256 unlockTime = endTime + c_executionDelay;

        Batch storage batch = s_poolBatches[poolId][batchId];
        batch.batchId = batchId;
        batch.startTime = startTime;
        batch.endTime = endTime;
        batch.unlockTime = unlockTime;
        batch.executed = false;
        batch.poolKey = poolKey;

        s_poolCurrentBatch[poolId] = batchId;

        emit BatchCreated(batchId, poolId, startTime, endTime);
    }

    /**
     * @notice Get batch information
     */
    function getBatchInfo(PoolId poolId, uint256 batchId) 
        external 
        view 
        returns (
            uint256 startTime,
            uint256 endTime,
            uint256 unlockTime,
            uint256 totalIntents,
            bool executed,
            address executor
        ) 
    {
        Batch storage batch = s_poolBatches[poolId][batchId];
        return (
            batch.startTime,
            batch.endTime,
            batch.unlockTime,
            batch.totalIntents,
            batch.executed,
            batch.executor
        );
    }

    /**
     * @notice Get number of intents in a batch
     */
    function getBatchIntentCount(PoolId poolId, uint256 batchId) 
        external 
        view 
        returns (uint256) 
    {
        return s_poolBatches[poolId][batchId].intents.length;
    }

    /**
     * @notice Check if a batch is ready for execution
     */
    function isBatchReady(PoolId poolId, uint256 batchId) 
        external 
        view 
        returns (bool) 
    {
        Batch storage batch = s_poolBatches[poolId][batchId];
        return !batch.executed && block.timestamp >= batch.unlockTime;
    }

    /**     
     * @notice Calculate surprise execution price using drand randomness
     * @dev Combines market price, random deviation, and user bounds for fair MEV protection
     * @param minPrice Minimum acceptable price (user's slippage protection)
     * @param maxPrice Maximum acceptable price (user's slippage protection)
     * @param drandRound The pre-committed drand round for this intent
     * @param key The pool key to get current market price
     * @return Randomized price around market, clamped to user bounds
     */
    function _calculateSurprisePrice(
        uint160 minPrice,
        uint160 maxPrice,
        uint256 drandRound,
        PoolKey memory key
    ) internal view returns (uint160) {
        // Validate user bounds
        if (minPrice >= maxPrice) {
            return minPrice; // Fallback to min if invalid bounds
        }
        
        // Get current market price from pool
        (uint160 marketPrice, , , ) = poolManager.getSlot0(key.toId());
        
        // Get drand randomness for the pre-committed round
        bytes32 randomness;
        if (address(s_drandOracle) != address(0) && drandRound > 0) {
            randomness = s_drandOracle.getRandomness(drandRound);
        }
        
        // If no drand randomness, use block-based randomness (less secure but functional)
        if (randomness == bytes32(0)) {
            randomness = keccak256(abi.encodePacked(
                block.timestamp,
                block.prevrandao,
                msg.sender
            ));
        }
        
        // Apply random deviation around market price (±1% for fairness)
        uint256 maxDeviationBps = 100; // 1% = 100 basis points
        uint256 deviation = (uint256(marketPrice) * maxDeviationBps) / 10000;
        
        // Calculate random offset: -deviation to +deviation
        uint256 randomValue = uint256(randomness) % (2 * deviation);
        int256 randomOffset = int256(randomValue) - int256(deviation);
        
        // Apply offset to market price
        int256 surprisePriceInt = int256(uint256(marketPrice)) + randomOffset;
        
        // Ensure positive price
        if (surprisePriceInt <= 0) {
            surprisePriceInt = int256(uint256(marketPrice));
        }
        
        uint160 surprisePrice = uint160(uint256(surprisePriceInt));
        
        // Clamp to user's bounds (respects slippage protection)
        if (surprisePrice < minPrice) {
            surprisePrice = minPrice;
        }
        if (surprisePrice > maxPrice) {
            surprisePrice = maxPrice;
        }
        
        return surprisePrice;
    }
    
    /**     
     * @notice Simple XOR decryption using drand randomness
     * @dev This is a simplified decryption for demo. Post hackathon would use proper AES or similar
     * @param data Encrypted data
     * @param key Decryption key (drand randomness)
     * @return Decrypted data
     */
    function _xorDecrypt(bytes calldata data, bytes32 key) internal pure returns (bytes memory) {
        bytes memory result = new bytes(data.length);
        for (uint256 i = 0; i < data.length; i++) {
            // XOR each byte with corresponding key byte (cycling through key)
            result[i] = data[i] ^ bytes1(key << ((i % 32) * 8));
        }
        return result;
    }
    
    /**
     * @notice Enable or disable drand encryption
     * @param enabled Whether to use drand encryption
     */
    function setDrandEncryption(bool enabled) external {
        require(address(s_drandOracle) != address(0), "No drand oracle set");
        s_useDrandEncryption = enabled;
    }
    
    /**
     * @notice Get pool statistics
     */
    function getPoolStats(PoolId poolId) 
        external 
        view 
        returns (
            uint256 totalBatches,
            uint256 totalIntents,
            uint256 currentBatch
        ) 
    {
        return (
            s_totalBatchesExecuted[poolId],
            s_totalIntentsProcessed[poolId],
            getCurrentBatchId(poolId)
        );
    }
}
