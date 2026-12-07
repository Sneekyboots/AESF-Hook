.PHONY: test test-gas backtest research parity lint provable deploy-local dry-run-sepolia deploy-sepolia sepolia-preflight sepolia-smoke-fork sepolia-smoke-live

test:
	forge test

test-gas:
	forge test --gas-report

parity:
	python3 tools/backtest/test_parity.py

backtest:
	python3 tools/backtest/run_backtest.py

research:
	python3 tools/research/scenario_study.py
	python3 tools/research/impulse_lag.py > docs/research/impulse_lag.json

lint:
	forge fmt --check
	python3 tools/backtest/test_parity.py

quality: test parity research lint

provable:
	python3 tools/research/provable_manifest.py

deploy-local:
	forge script script/DeployLocal.s.sol --rpc-url http://127.0.0.1:8545 --broadcast

sepolia-preflight:
	@set -a && . ./.env && set +a && \
	  test -n "$$SEPOLIA_RPC_URL" || (echo "Missing SEPOLIA_RPC_URL in .env" && exit 1) && \
	  echo "chainId: $$(cast chain-id --rpc-url "$$SEPOLIA_RPC_URL")" && \
	  ADDR=$$(cast wallet address --private-key "$$PRIVATE_KEY") && \
	  echo "deployer: $$ADDR" && \
	  echo "balance: $$(cast balance "$$ADDR" --rpc-url "$$SEPOLIA_RPC_URL" --ether) ETH"

# Forge needs 0x on hex keys; cast accepts either — normalize once after loading .env
define SEPOLIA_ENV
set -a && . ./.env && set +a && \
case "$$PRIVATE_KEY" in 0x*|0X*) ;; *) export PRIVATE_KEY="0x$$PRIVATE_KEY" ;; esac
endef

dry-run-sepolia:
	$(SEPOLIA_ENV) && \
	forge script script/DeployAESF.s.sol \
	  --rpc-url "$$SEPOLIA_RPC_URL" \
	  --chain-id 11155111 \
	  --private-key "$$PRIVATE_KEY"

deploy-sepolia:
	$(SEPOLIA_ENV) && \
	forge script script/DeployAESF.s.sol \
	  --rpc-url "$$SEPOLIA_RPC_URL" \
	  --chain-id 11155111 \
	  --private-key "$$PRIVATE_KEY" \
	  --broadcast \
	  --slow

# Fork Sepolia: full scenario on deployed hook (no extra gas). Writes docs/sepolia_smoke_results.json
sepolia-smoke-fork:
	$(SEPOLIA_ENV) && export FORK_SEPOLIA=1 && \
	forge test --match-contract AESFHookSepoliaSmokeTest -vv

# Live Sepolia: new test-token pool + swaps on deployed hook. Writes docs/sepolia_live_smoke.json
sepolia-smoke-live:
	$(SEPOLIA_ENV) && \
	forge script script/SepoliaInitAndSmoke.s.sol \
	  --rpc-url "$$SEPOLIA_RPC_URL" \
	  --chain-id 11155111 \
	  --private-key "$$PRIVATE_KEY" \
	  --broadcast \
	  --slow \
	  -vv