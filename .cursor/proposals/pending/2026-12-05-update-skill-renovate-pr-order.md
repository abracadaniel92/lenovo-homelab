# Proposal: Renovate PRs in update-homelab-service (apply first, merge second)

**Target:** `.cursor/skills/update-homelab-service/SKILL.md`, intro (line 19, next
to the weekly-check note) and step 6 "Pull the new image" (line 110, pinned tags).

**What's missing:** the skill predates Renovate actually running (app installed
2026-12-05, 11 `:latest` images pinned the same day, log 2026-12-05). It doesn't
say how a Renovate PR relates to a live update, and both obvious readings are wrong:
- "Merge and `git pull` = deployed": false for containers. The pull only changes
  the tag in the file; the container keeps its old image until `up -d`. A merged
  but unapplied bump then goes live by surprise the next time anyone runs `up -d`
  in that folder for an unrelated reason.
- For stacks run from `/home/docker-projects/` (cloudflared, homepage, linkwarden,
  mosquitto, portainer, and the rest of `mirror-live-compose.sh` STACKS), the pull
  does nothing, and the next `mirror-live-compose.sh` copies the older live file
  over the repo and silently undoes the merged bump.

**Suggested addition** (short section, e.g. "Updates proposed by Renovate"):

> A Renovate PR is a proposal, not a deploy. Apply first, merge second:
> 1. Read the PR's release notes (major bump: its own session, upgrade notes first).
> 2. On lemongrab, put the new tag in the file the stack runs from (repo file for
>    stacks under `/opt/homelab/docker/`, the live file for `/home/docker-projects/`
>    stacks; `docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' <ctr>`
>    tells which), then follow steps 6-onward of this skill (pull, up -d, verify,
>    the URL people use; `verify-services.sh` if network-facing).
> 3. Merge the PR, then `git pull` on lemongrab. That pull should change nothing;
>    for live-path stacks run `mirror-live-compose.sh` and expect an empty diff.
>
> Merged means "this is what runs". Never leave a merged bump unapplied.

**Also:** line 19 says the weekly check "never sees newer releases of pinned tags";
add "Renovate PRs cover those (since 2026-12-05)".

**Field test 2026-12-09** (log 2026-12-09, 7 PRs): step 3 was done as "commit the
applied change straight to `main`, push, close the PR with a comment" instead of
merge + `git pull`, so lemongrab never needed a pull (pull = deploy). Worked cleanly;
consider making that the documented step 3. Also: check the running version before
pinning (`:latest` containers can already be newer than the PR's tag), use
`--no-deps` (several compose files have drifted pins on sibling services, e.g.
Outline), dump the DB before app bumps that migrate (Mattermost), and
`--profile productivity` for outline/mattermost (services hidden without it).
