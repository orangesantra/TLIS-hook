// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/**
 * @title DrandOracle
 * @notice Simple drand randomness oracle for time-lock decryption
 * @dev  Verify BLS signatures on-chain, for now simplest version is used.
 */
contract DrandOracle {
    
    // -----------------------------------------------
    // State Variables
    // -----------------------------------------------
    
    /// @notice Mapping from drand round number to randomness value
    mapping(uint256 => bytes32) public randomness;
    
    /// @notice Trusted relayer address (can submit drand values)
    address public relayer;
    
    /// @notice Contract owner
    address public owner;
    
    /// @notice drand round time in seconds (Quicknet: 3 seconds per round)
    uint256 public constant ROUND_TIME = 3;
    
    /// @notice Genesis time (drand Quicknet: 1692803367)
    uint256 public genesisTime;
    
    // -----------------------------------------------
    // Events
    // -----------------------------------------------
    
    event RandomnessSubmitted(uint256 indexed round, bytes32 randomness, uint256 timestamp);
    event RelayerUpdated(address indexed oldRelayer, address indexed newRelayer);
    
    // -----------------------------------------------
    // Errors
    // -----------------------------------------------
    
    error OnlyRelayer();
    error OnlyOwner();
    error InvalidRound();
    error RandomnessAlreadySet();
    
    // -----------------------------------------------
    // Constructor
    // -----------------------------------------------
    
    constructor(address _relayer, uint256 _genesisTime) {
        relayer = _relayer;
        owner = msg.sender;
        genesisTime = _genesisTime;
    }
    
    // -----------------------------------------------
    // External Functions
    // -----------------------------------------------
    
    /**
     * @notice Submit drand randomness for a specific round
     * @param round The drand round number
     * @param rand The randomness value (32 bytes)
     * @dev TODO: post hackathon, this would verify BLS signature proof
     */
    function submitRandomness(uint256 round, bytes32 rand) external {
        if (msg.sender != relayer) revert OnlyRelayer();
        if (randomness[round] != bytes32(0)) revert RandomnessAlreadySet();
        
        // Basic validation: round should not be too far in future
        uint256 expectedRound = getCurrentRound();
        if (round > expectedRound + 10) revert InvalidRound(); // Allow small buffer
        
        randomness[round] = rand;
        
        emit RandomnessSubmitted(round, rand, block.timestamp);
    }
    
    /**
     * @notice Batch submit multiple rounds (gas efficient)
     * @param rounds Array of round numbers
     * @param randomnessValues Array of randomness values
     */
    function submitRandomnessBatch(
        uint256[] calldata rounds,
        bytes32[] calldata randomnessValues
    ) external {
        if (msg.sender != relayer) revert OnlyRelayer();
        require(rounds.length == randomnessValues.length, "Length mismatch");
        
        for (uint256 i = 0; i < rounds.length; i++) {
            if (randomness[rounds[i]] == bytes32(0)) {
                randomness[rounds[i]] = randomnessValues[i];
                emit RandomnessSubmitted(rounds[i], randomnessValues[i], block.timestamp);
            }
        }
    }
    
    /**
     * @notice Get randomness for a specific round
     * @param round The drand round number
     * @return The randomness value (returns 0 if not available)
     */
    function getRandomness(uint256 round) external view returns (bytes32) {
        return randomness[round];
    }
    
    /**
     * @notice Check if randomness is available for a round
     * @param round The drand round number
     * @return True if randomness is available
     */
    function isAvailable(uint256 round) external view returns (bool) {
        return randomness[round] != bytes32(0);
    }
    
    /**
     * @notice Calculate current drand round based on block timestamp
     * @return Current round number
     */
    function getCurrentRound() public view returns (uint256) {
        if (block.timestamp < genesisTime) return 0;
        return (block.timestamp - genesisTime) / ROUND_TIME;
    }
    
    /**
     * @notice Calculate round number for a future timestamp
     * @param timestamp Future timestamp
     * @return Round number at that timestamp
     */
    function getRoundAt(uint256 timestamp) public view returns (uint256) {
        if (timestamp < genesisTime) return 0;
        return (timestamp - genesisTime) / ROUND_TIME;
    }
    
    /**
     * @notice Calculate timestamp when a round will be published
     * @param round The round number
     * @return Timestamp when round will be available
     */
    function getRoundTime(uint256 round) public view returns (uint256) {
        return genesisTime + (round * ROUND_TIME);
    }
    
    // -----------------------------------------------
    // Admin Functions
    // -----------------------------------------------
    
    /**
     * @notice Update the relayer address
     * @param newRelayer New relayer address
     */
    function updateRelayer(address newRelayer) external {
        if (msg.sender != owner) revert OnlyOwner();
        address oldRelayer = relayer;
        relayer = newRelayer;
        emit RelayerUpdated(oldRelayer, newRelayer);
    }
    
    /**
     * @notice Transfer ownership
     * @param newOwner New owner address
     */
    function transferOwnership(address newOwner) external {
        if (msg.sender != owner) revert OnlyOwner();
        owner = newOwner;
    }
}
