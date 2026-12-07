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

1. **Settings → General** — repo must be **Public** (required for free GitHub Pages on personal accounts).
2. Push this repo so the workflow creates branch **`gh-pages`** (or run **Actions → Deploy demo → Run workflow**).
3. **Settings → Pages** → **Build and deployment**:
   - **Source:** Deploy from a branch
   - **Branch:** `gh-pages` / **/(root)**
4. Wait ~1–2 min, open **https://sneekyboots.github.io/AESF-Hook/**

If you previously set Source to “GitHub Actions” and saw `deploy-pages` **404**, switch to **branch `gh-pages`** as above — this workflow does not use `actions/deploy-pages`.

On-chain quotes use `getFee` / `getPoolSnapshot` on the deployed hook.