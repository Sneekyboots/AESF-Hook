# AESF-H fee explorer

Static UI mirroring `AESFFeeMath` + smoothing rules (offline).

## Local

```bash
python3 -m http.server 8080
```

Open `http://localhost:8080`.

## Live (GitHub Pages)

**https://sneekyboots.github.io/AESF-Hook/** (after one-time setup below).

### One-time setup (fixes `deploy-pages` 404)

1. Open **https://github.com/Sneekyboots/AESF-Hook/settings/pages**
2. Under **Build and deployment → Source**, choose **GitHub Actions** (not “Deploy from a branch”).
3. If you do not see “GitHub Actions”, set visibility to **Public** (Settings → General), then reload Pages settings.
4. **Actions → Deploy demo (GitHub Pages) → Run workflow** (or push to `master`).
5. If prompted, approve the **`github-pages`** environment under **Settings → Environments**.

The upload step can succeed while **deploy** returns **404** until step 2 is done.

Pushes to `master` that touch `demo/` or `.github/workflows/pages.yml` auto-deploy after that.

On-chain quotes use `getFee` / `getPoolSnapshot` on the deployed hook.