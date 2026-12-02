# Proposal: drop the "written with AI help" step from blog-review

**Target:** `.cursor/skills/blog-review/SKILL.md`, section "Writing a post"

**What misled:** the skill says to put a note under the title that the post was written
with AI help. On 2026-12-01 the owner removed that line from every post and draft in
portfolio_v2 (commit 1286720 there). Following the skill would add it back.

**Suggested change:** delete the sentence "Put a short note under the title that it was
written with AI help and reviewed by the author."

**Also worth adding:** before listing drafts, `git fetch` in portfolio_v2. On 2026-12-02
lemongrab's clone was 7 commits behind and showed 4 drafts instead of 14.
