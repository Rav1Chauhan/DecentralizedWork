# DeWork: freelance escrow on Ethereum

A testnet dApp where employers deposit a job's price into a smart contract and release it to the freelancer they hire.

**Live demo:** https://decentralized-work.vercel.app/
**Contract (Sepolia):** [`0x814E7e792E17dbdbe705e8B0bAC06CeB97133207`](https://sepolia.etherscan.io/address/0x814E7e792E17dbdbe705e8B0bAC06CeB97133207)

> **Warning:** this is a learning project with known security bugs. Use Sepolia test ETH only and never deploy it to mainnet.

## Features

- Employer and freelancer registration
- Job listings funded with an ETH deposit
- Hiring and escrow payment release
- Late penalty of 5% per started day after the deadline, up to 100%
- Employer withdrawals and contract ownership transfer

## Tech stack

- Solidity and Foundry
- React, Vite and ethers.js
- MetaMask, Sepolia and Vercel

## How to use the demo

1. Install MetaMask and get some Sepolia ETH from a faucet.
2. Open the demo and click **Connect wallet**.
3. As an employer, register and post a job with a small deposit such as `0.001` ETH.
4. From a second account, register as a freelancer.
5. Switch back to the employer, hire the freelancer and release the payment.

## Project structure

```
src/         Smart contracts (Dework.sol, types.sol)
test/        Foundry tests
script/      Deployment script
dework-app/  React frontend
```

## Run locally

Contracts (requires [Foundry](https://book.getfoundry.sh/)):

```bash
git clone --recursive https://github.com/Rav1Chauhan/DecentralizedWork.git
cd DecentralizedWork
forge build
forge test
```

Frontend (requires Node.js 18 or newer):

```bash
cd dework-app
npm install
npm run dev
```

Open http://localhost:5173.

## Deploy the contract

Create a `.env` file in the repo root (never commit it):

```bash
SEPOLIA_RPC_URL=<your RPC URL>
OWNER=<your wallet address>
```

Then import a test wallet and deploy:

```bash
cast wallet import deployer --interactive
source .env
export OWNER
forge script script/Deploy.s.sol:DeployDework \
  --rpc-url $SEPOLIA_RPC_URL \
  --account deployer \
  --broadcast \
  --skip-simulation
```

`--skip-simulation` lets the RPC estimate gas. Without it, some Foundry versions run out of gas on Sepolia.

After redeploying, update `ADDRESS` at the top of `dework-app/src/App.jsx`.

## Known issues

- `_sendPaymentToFreelancer` is public, so anyone can drain the contract.
- Anyone can register with an existing employer ID and take over that account.
- `withdrawAmount` has no caller check and can remove funds committed to a job.
- Late penalties stay locked in the contract.
- The penalty is based on when payment is released, not when work was delivered.
- Freelancers can be hired without accepting the job.

## Roadmap

- Fix the issues above and add tests for each
- Add job cancellation, work submission and freelancer acceptance
- Add dispute resolution
