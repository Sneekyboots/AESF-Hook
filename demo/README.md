# AESF-H fee explorer

Static UI mirroring `AESFFeeMath` + smoothing rules (offline).

## Local

```bash
python3 -m http.server 8080
```

Open `http://localhost:8080`.

## Live (GitHub Pages)

**https://sneekyboots.github.io/AESF-Hook/** (after one-time setup below).

### One-time setup

1. **Settings → General** — repo **Public** (free Pages on personal accounts).
2. **Settings → Pages** → **Build and deployment** → **Source: GitHub Actions** (not Jekyll from repo root).
3. **Actions → Deploy demo (GitHub Pages) → Run workflow** (or push when `demo/` changes).
4. Open **https://sneekyboots.github.io/AESF-Hook/**

Do **not** use the template **“Deploy Jekyll with GitHub Pages”** workflow — this repo is Foundry + static `demo/index.html`, not a Jekyll site.

On-chain quotes use `getFee` / `getPoolSnapshot` on the deployed hook.