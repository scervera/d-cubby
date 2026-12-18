# D-cubby documentation

Docs will be added here as features land: installation, configuration reference, storage
providers, AI providers, backup and restore, upgrading.

| Area | Doc |
|------|-----|
| Installing, upgrading, backups and restoring | [01-INSTALL/README.md](../01-INSTALL/README.md) |
| LAN HTTPS (certificates for a private network) | [01-INSTALL/README.md#lan-https](../01-INSTALL/README.md#lan-https) |
| Behind Cloudflare's proxy (Origin Certificate, drop folder address) | [01-INSTALL/README.md#behind-cloudflare](../01-INSTALL/README.md#behind-cloudflare) |
| Network drops: Finder, Windows, Cyberduck into watched folders | [04-USING/network-drops.md](../04-USING/network-drops.md) |
| In-app Help (the Help page in the web app): one Markdown article per topic and language, listed in `src/lib/help/topics.ts`; update every language when a feature changes | [apps/web/content/help/](../../apps/web/content/help/) |
| All settings (.env) | [../../.env.example](../../.env.example) |
| Design system: tokens, shared components, checks | [03-DEVELOPMENT/design-system.md](../03-DEVELOPMENT/design-system.md) |
| UI ported from Iglesium (and porting fixes from it) | [03-DEVELOPMENT/ported-from-iglesium.md](../03-DEVELOPMENT/ported-from-iglesium.md) |
| Roadmap: watched folders on attached file systems | [02-ROADMAP/watched-folders-on-attached-storage.md](../02-ROADMAP/watched-folders-on-attached-storage.md) |

Conventions: kebab-case file names, one topic per file, index new docs here.
