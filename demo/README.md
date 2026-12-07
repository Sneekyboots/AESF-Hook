# AESF-H fee explorer

Static UI mirroring `AESFFeeMath` + smoothing rules (offline).

## Local

```bash
python3 -m http.server 8080
```

Open `http://localhost:8080`.

## Live (GitHub Pages)

After enabling **Settings → Pages → Build and deployment: GitHub Actions**, pushes to `master` that touch `demo/` deploy:

**https://sneekyboots.github.io/AESF-Hook/**

On-chain quotes use `getFee` / `getPoolSnapshot` on the deployed hook.