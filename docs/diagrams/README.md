# Architecture diagrams

SVG sources live in this folder. They are referenced from the project [README.md](../../README.md).

To regenerate from Mermaid (optional), install `@mermaid-js/mermaid-cli` and run:

```bash
for f in docs/diagrams/sources/*.mmd; do
  npx @mermaid-js/mermaid-cli -i "$f" -o "${f%.mmd}.svg" -b transparent
done
```

The committed `.svg` files are the canonical images for GitHub and offline docs.