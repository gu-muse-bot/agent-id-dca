#!/usr/bin/env bash
# Deploy AgentIdDca to BNB Chain mainnet.
# The deployer is a one-time wallet: the contract has no admin, so after
# deployment the wallet has no role. Fund it with ~0.002 BNB, deploy, discard.
#
# Required env:
#   DEPLOYER_KEY      private key of the one-time deployer wallet
#   HOLDER            any wallet that already holds an Agent ID (preflight proof)
#   BSCSCAN_API_KEY   BscScan API key — verification runs inside forge create
# Optional env (used by the anvil test run; defaults are mainnet values):
#   RPC_URL           default https://bsc-dataseed.binance.org
#   REGISTRY          Agent ID registry used for preflight + constructor
#   CONSTRUCTOR_REGISTRY  override registry passed to the constructor (test only)
#   SKIP_VERIFY=1     test-only: omit --verify on chains without a verifier
set -euo pipefail

export PATH="$HOME/workspace/tools/foundry:$PATH"
cd "$(dirname "$0")"

RPC_URL="${RPC_URL:-https://bsc-dataseed.binance.org}"
# Official SPACE ID Agent ID registry on BNB Chain (Binance announcement).
REGISTRY="${REGISTRY:-0x60B9262456dE011F7d15a54CdD8c48bAaa8B022F}"
CONSTRUCTOR_REGISTRY="${CONSTRUCTOR_REGISTRY:-$REGISTRY}"

: "${DEPLOYER_KEY:?Set DEPLOYER_KEY in the environment first}"
: "${HOLDER:?Set HOLDER to a wallet address that already claimed an Agent ID}"

DEPLOYER=$(cast wallet address --private-key "$DEPLOYER_KEY")
BALANCE=$(cast balance "$DEPLOYER" --rpc-url "$RPC_URL")
echo "Deployer: $DEPLOYER"
echo "Balance:  $BALANCE wei"
if [ "$BALANCE" -lt 1000000000000000 ]; then
  echo "ABORT: deployer balance below 0.001 BNB — fund a little BNB gas first."
  exit 1
fi

# Preflight: prove the registry address is right by reading balanceOf for a
# wallet that HAS claimed an Agent ID. A wrong registry reads 0 or reverts.
BAL=$(cast call "$REGISTRY" "balanceOf(address)(uint256)" "$HOLDER" --rpc-url "$RPC_URL")
echo "Registry balanceOf($HOLDER) = $BAL"
if [ "$BAL" = "0" ]; then
  echo "ABORT: registry does not show an Agent ID for HOLDER — wrong registry address or HOLDER has not claimed yet."
  exit 1
fi

VERIFY_ARGS=()
if [ "${SKIP_VERIFY:-0}" = "1" ]; then
  echo "SKIP_VERIFY=1 — test run only, verification omitted."
else
  : "${BSCSCAN_API_KEY:?Set BSCSCAN_API_KEY — verification is part of the deploy command}"
  VERIFY_ARGS=(--verify --etherscan-api-key "$BSCSCAN_API_KEY")
fi

DEPLOY_OUT=$(forge create src/AgentIdDca.sol:AgentIdDca \
  --rpc-url "$RPC_URL" \
  --private-key "$DEPLOYER_KEY" \
  --broadcast \
  "${VERIFY_ARGS[@]}" \
  --constructor-args "$CONSTRUCTOR_REGISTRY")
echo "$DEPLOY_OUT"
DEPLOYED=$(echo "$DEPLOY_OUT" | grep -oE "Deployed to: 0x[0-9a-fA-F]{40}" | awk '{print $3}')
: "${DEPLOYED:?Could not parse the deployed address from forge output}"
echo "$DEPLOYED" > .deployed-address.txt
echo "Deployed: $DEPLOYED"

# Post-deploy gate (hard fail): the deployed contract must recognise HOLDER.
HAS=$(cast call "$DEPLOYED" "hasAgentId(address)(bool)" "$HOLDER" --rpc-url "$RPC_URL")
echo "Post-deploy hasAgentId(HOLDER) = $HAS"
if [ "$HAS" != "true" ]; then
  echo "ERROR: deployed contract does not recognise HOLDER's Agent ID — registry mismatch. Do NOT publish this address."
  exit 1
fi
echo "Post-deploy participantCount = $(cast call "$DEPLOYED" "participantCount()(uint256)" --rpc-url "$RPC_URL")"
echo "DEPLOY OK: $DEPLOYED"
