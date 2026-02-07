# TLIS UI

Time-Locked Intent Settlement - Frontend Interface

## 🚀 Quick Start

**Just open the file in your browser:**

```bash
# Open directly
open index.html

# Or with a local server
python -m http.server 8000
# Then visit: http://localhost:8000
```

**That's it!** No npm, no build, no dependencies to install.

## ✨ What You Get

- **Single HTML file** - Everything in one place
- **Zero build process** - No compilation needed
- **Instant load** - No node_modules, just open and run
- **ethers.js from CDN** - Lightweight Web3 integration

- **Submit Encrypted Intents** - XOR encryption with drand randomness
- **Real-time Batch Monitoring** - Live countdown timers and status updates
- **Keeper Execution** - Priority execution window for registered keepers
- **Activity Feed** - Track your pending and executed intents
- **One-Page Dashboard** - All features accessible without navigation

## ✨ What You Get

- **Single HTML file** - Everything in one place
- **Zero build process** - No compilation needed
- **Instant load** - No node_modules, just open and run
- **ethers.js from CDN** - Lightweight Web3 integration

## 📦 Features

- **Submit Encrypted Intents** - XOR encryption with drand randomness
- **Real-time Batch Monitoring** - Live countdown timers and status updates
- **Keeper Execution** - Priority execution window for registered keepers
- **Activity Feed** - Track your pending and executed intents
- **One-Page Dashboard** - All features accessible without navigation

## 🏗️ File Structure

```
ui/
└── index.html          # Everything in one file!
    ├── HTML structure
    ├── <style> CSS
    └── <script> JavaScript
```

## 🎨 Design System

- **Dark gradient background** - Professional DeFi aesthetic  
- **Glass-morphism cards** - Subtle transparency with blur
- **Real-time countdowns** - Updates every second
- **Emojis for icons** - No icon libraries needed
- **Responsive layout** - Works on desktop & mobile

## 🔐 Keeper Execution Logic

```
After batch unlocks:
├─ First 60s: KEEPER PRIORITY
│   └─ Only registered keepers can execute
│   └─ Button shows "🛡️ Keeper Priority"
│
└─ After 60s: PUBLIC EXECUTION
    └─ Anyone can execute
    └─ Button shows "⚡ Execute Batch"
```

## 📝 Next Steps (TODO in JavaScript)

The HTML file has placeholder functions. You need to implement:

1. **Contract ABIs** - Add TLISHook ABI
2. **Read functions** - getCurrentBatchId, getBatchInfo, balances
3. **Write functions** - submitIntent, executeBatch, registerKeeper
4. **Drand integration** - Fetch real randomness from drand API
5. **XOR encryption** - Implement encryption logic

## 🛠️ Tech Stack

- **Pure HTML/CSS/JS** - No framework
- **ethers.js (CDN)** - Web3 interactions
- **Vanilla JavaScript** - No dependencies
- **CSS Grid/Flexbox** - Responsive layout

**Total file size: ~20KB** 🎯

## 🔗 Deployed Contracts (Sepolia)

Update these in the HTML file's JavaScript section:

- **TLISHook**: `0xF1CB36943FF487579B02BC2CAcA1a20e071DC0C0`
- **Pool Manager**: `0x7Da1D65F8B249183667cdE74C5CBD46dD38AA829`
- **TEST_USDC**: `0xEC476a01F537992aD68D8C16AAcc12a214f05dAC`
- **TEST_WETH**: `0x7D07C0A8a726aa9c30d5477F15Aa1D0B8532c589`

## 🚀 Development Tips

1. **Use browser DevTools** - All logs go to console
2. **Test with MetaMask** - Make sure you're on Sepolia
3. **CORS?** Use `python -m http.server` instead of file://
4. **Edit inline** - All code is in one file, easy to modify

