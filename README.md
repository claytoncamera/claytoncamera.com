# claytoncamera.com

Personal site for Clayton Camera. Static HTML, served by GitHub Pages from `main` (`CNAME` → `claytoncamera.com`).

This is the home base for the creator brand `@camera_man_clay`. Most new visitors arrive on a phone from Instagram or TikTok.

## Pages

- `/` — mobile-first hub: who Clayton is, now, building, selected builds, watch, about, contact
- `/about/` — short bio
- `/work/` — ventures and builds
- `/writing/` — public notes

Existing article URLs stay in place. A few older search-program / entity write-ups are unlisted and marked `noindex` so the URLs still resolve while they stay off the public hub.

## Maintenance

- Keep the Person `@id` `https://claytoncamera.com/#person` on the homepage. Other sites reference it.
- New public page → add it to `sitemap.xml` and `PAGES` in `tests/seo-scan.sh`.
- Do not put partner names, pay, phone numbers, client names, or internal tool URLs on this site.
- Run `bash tests/seo-scan.sh` before shipping.
