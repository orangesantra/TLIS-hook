/**
 * Client-side encryption example for Time-Locked Intent Settlement
 * 
 * This demonstrates how users would encrypt their trading intents
 * using drand time-lock encryption before submitting on-chain.
 */

const ethers = require('ethers');

// drand Quicknet configuration
const DRAND_QUICKNET = {
    chainHash: "52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971",
    genesis: 1692803367,  // Aug 23, 2023
    period: 3,            // 3 second rounds
    publicKey: "83cf0f2896adee7eb8b5f01fcad3912212c437e0073e911fb90022d3e760183c8c4b450b6a0a6c3ac6a5776a2d1064510d1fec758c921cc22b0e17e63aaf4bcb5ed66304de9cf809bd274ca73bab4af5a6e9c76a4bc09e76eae8991ef5ece45a"
};

/**
 * Calculate drand round number for a given timestamp
 */
function getRoundAt(timestamp) {
    const elapsed = timestamp - DRAND_QUICKNET.genesis;
    return Math.floor(elapsed / DRAND_QUICKNET.period);
}

/**
 * Fetch drand randomness for a specific round
 */
async function fetchDrandRandomness(round) {
    const url = `https://api.drand.sh/52db9ba70e0cc0f6eaf7803dd07447a1f5477735fd3f661792ba94600c84e971/public/${round}`;
    
    try {
        const response = await fetch(url);
        const data = await response.json();
        
        // Convert randomness to bytes32
        const randomnessHex = '0x' + Buffer.from(data.randomness, 'hex').toString('hex');
        return randomnessHex;
    } catch (error) {
        console.error('Error fetching drand:', error);
        return null;
    }
}

/**
 * Simple XOR encryption (matching on-chain decryption)
 * Note: In production, use proper AES encryption with drand as key derivation
 */
function xorEncrypt(data, key) {
    const dataBytes = Buffer.from(data.slice(2), 'hex');
    const keyBytes = Buffer.from(key.slice(2), 'hex');
    
    const result = Buffer.alloc(dataBytes.length);
    for (let i = 0; i < dataBytes.length; i++) {
        result[i] = dataBytes[i] ^ keyBytes[i % keyBytes.length];
    }
    
    return '0x' + result.toString('hex');
}

/**
 * Encode trading intent
 */
function encodeIntent(params) {
    const abiCoder = new ethers.AbiCoder();
    return abiCoder.encode(
        ['address', 'address', 'bool', 'int256', 'uint160', 'uint160'],
        [
            params.tokenIn,
            params.tokenOut,
            params.zeroForOne,
            params.amountSpecified,
            params.sqrtPriceLimitX96Min,
            params.sqrtPriceLimitX96Max
        ]
    );
}

/**
 * Create encrypted intent for submission
 */
async function createEncryptedIntent(intentParams, unlockTimestamp) {
    // 1. Encode the intent
    const encodedIntent = encodeIntent(intentParams);
    console.log('Encoded intent:', encodedIntent);
    
    // 2. Calculate target drand round
    const targetRound = getRoundAt(unlockTimestamp);
    console.log('Target drand round:', targetRound);
    
    // 3. Fetch future drand randomness (for demo - in reality unknown until round)
    // In production, users would encrypt with drand public key using IBE
    const futureRandomness = await fetchDrandRandomness(targetRound);
    
    if (!futureRandomness) {
        console.log('Using current round for demo...');
        const currentRound = getRoundAt(Date.now() / 1000);
        const currentRandomness = await fetchDrandRandomness(currentRound);
        
        if (!currentRandomness) {
            throw new Error('Cannot fetch drand randomness');
        }
        
        const encrypted = xorEncrypt(encodedIntent, currentRandomness);
        return { encrypted, round: currentRound, key: currentRandomness };
    }
    
    // 4. Encrypt the intent
    const encrypted = xorEncrypt(encodedIntent, futureRandomness);
    
    return {
        encrypted,
        round: targetRound,
        key: futureRandomness
    };
}

/**
 * Example usage
 */
async function example() {
    // Define trading intent
    const intent = {
        tokenIn: '0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2',  // WETH
        tokenOut: '0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48', // USDC
        zeroForOne: true,
        amountSpecified: ethers.parseEther('1'),              // 1 ETH
        sqrtPriceLimitX96Min: 0n,                              // Min price
        sqrtPriceLimitX96Max: 2n ** 160n - 1n                  // Max price
    };
    
    // Intent should unlock in 6 minutes (5 min batch + 1 min delay)
    const unlockTime = Math.floor(Date.now() / 1000) + (6 * 60);
    
    console.log('Creating encrypted intent...');
    const { encrypted, round, key } = await createEncryptedIntent(intent, unlockTime);
    
    console.log('\n=== Encrypted Intent ===');
    console.log('Encrypted Data:', encrypted);
    console.log('drand Round:', round);
    console.log('Encryption Key:', key);
    
    // This encrypted data would be submitted to the hook
    console.log('\n=== Submit to Hook ===');
    console.log('Call: submitIntent(', encrypted, ', { value: 0.001 ETH })');
    
    // Verification: decrypt it back
    console.log('\n=== Verification (Decrypt) ===');
    const decrypted = xorEncrypt(encrypted, key);
    console.log('Decrypted matches original:', decrypted === encodeIntent(intent));
}

// Run example if called directly
if (require.main === module) {
    example().catch(console.error);
}

module.exports = {
    getRoundAt,
    fetchDrandRandomness,
    xorEncrypt,
    encodeIntent,
    createEncryptedIntent
};
