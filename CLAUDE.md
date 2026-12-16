# Notes for anyone (human or AI) changing this site

- This is the 3D print service order site: a static site on GitHub Pages with a Supabase backend
  (project "3D Print Service", ref `enriaczxbxqggnwepwuj`, org "Mini makers Uganda", region eu-west-2).
- Progress and decisions live in `docs/PROGRESS.md`. Update it in the same commit as any change.
- The maintainer guide is `docs/MAINTAINER-GUIDE.md`. Every change updates the matching section and adds a line to its Change log in the same commit.
- Every database change is saved as a new file in `supabase/migrations/` (never edit old ones).
- New features go on `test.html` first; copy to the live page only when asked.
- Never commit secrets (service-role keys, Brevo API keys). Only the Supabase publishable/anon key may appear in the site's code.
- Project files are also kept on the owner's Drive: `G:\My Drive\other projects\3D Print Service`.
