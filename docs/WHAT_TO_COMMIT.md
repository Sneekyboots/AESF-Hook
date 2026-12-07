# Which JSON files to commit

Short guide for pushes / PRs. **Never commit:** `.env`, anything under `cache/`, `out/`.

## Commit (evidence + addresses)

| Path | Why |
|------|-----|
| `deployments/11155111.json` | Sepolia hook addresses |
| `deployments/11155111_smoke_pool.json` | Demo pool pointer |
| `deployments/31337.json` | Optional; local Anvil replay |
| `docs/backtest_results.json` | README / RESULTS numbers |
| `docs/sepolia_smoke_results.json` | Fork smoke fees |
| `docs/sepolia_live_smoke.json` | Live broadcast fee snapshot |
| `docs/research/provable_manifest.json` | `make provable` output |
| `docs/research/scenario_results.json` | Multi-seed study |
| `docs/research/impulse_lag.json` | H2 lag artifact |
| `tools/research/config.json` | Scenario script config |
| `broadcast/**/run-latest.json` (Sepolia only) | Public tx replay; no private keys |

Human story: [`LIVE_SEPOLIA.md`](LIVE_SEPOLIA.md) duplicates the important tx hashes — you could skip `broadcast/` if you only want small repos.

## Do not commit

| Path | Why |
|------|-----|
| `cache/**` | Build + script metadata (gitignored) |
| `broadcast/*/31337/**` | Local Anvil (gitignored) |
| `broadcast/**/dry-run/**` | Simulations (gitignored) |
| `broadcast/**/run-<timestamp>.json` | Duplicate of `run-latest` (gitignored) |
| `broadcast/**/*.recovery.lock` | Forge lock files (gitignored) |
| `.env` | Secrets (gitignored) |

## Minimal push (portfolio readme only)

If you want the smallest useful set:

1. `deployments/11155111.json`
2. `docs/sepolia_smoke_results.json`
3. `docs/LIVE_SEPOLIA.md` + `README.md`

Regenerate the rest with `make provable`, `make research`, `make sepolia-smoke-fork`.