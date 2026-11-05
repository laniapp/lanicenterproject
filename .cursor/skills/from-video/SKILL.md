---
name: from-video
description: >-
  When the user pastes a TikTok, YouTube, X, or other video link, resolve it,
  install a public skill if the video names one, otherwise write a project
  skill from what the video actually says, then apply that skill only inside
  the current area. Use on every video URL, vt.tiktok.com link, or "get the
  skills from this video".
---

# From video

1. Resolve the link with `yt-dlp --skip-download --print` (title, uploader, description). Save media under `/tmp` only. Do not commit it.
2. If the description names a public skill repo, install it once:
   `npx skills add <owner/repo> -g -a cursor -y --copy`
   Skip the install when that skill is already in `~/.agents/skills` or `.cursor/skills`.
3. If no public skill exists, add one short skill at `.cursor/skills/<name>/SKILL.md`. Include only practices the video stated. Do not invent extra steps.
4. Apply inside the current area paths only. Do not rewrite other apps. If the video is ambiguous, list the assumptions and stop.
5. Social publish skills (PostZen, Instagram, LinkedIn) do not post until the user names the account and says yes to that post.
