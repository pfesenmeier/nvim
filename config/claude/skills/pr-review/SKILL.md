---
name: pr-review
description: Full code review of current branch changes (correctness, security, tests, architecture)
allowed-tools: Bash, Read, Write, Grep, Glob, Skill, mcp__plugin_chrome-devtools-mcp_chrome-devtools
argument-hint: "[focus-area]"
---

Perform a thorough code review of the current branch's changes. Follow these phases in order.

Do not run the test suite, linters, type checks or builds as part of the review. CI runs those. Judge test coverage by reading the tests.

Phase 4 checks the change by running the app locally and using the feature. Its results go in their own file under `~/Documents/pr-validations/`, separate from the review, so later reviews of the same branch can reuse them instead of testing the same thing again. Skip Phase 4 only if the user says to.

Do not read earlier reviews in `~/Documents/pr-reviews/`. Each review is done fresh from the code. The only thing carried over from earlier runs is the manual validation results, and they are used only to decide which validations still need to be run.

The final review must be saved to `~/Documents/pr-reviews/` as a markdown file, in addition to being printed to the terminal. Create the directory with `mkdir -p ~/Documents/pr-reviews` if it does not already exist. Name the file `<YYYY-MM-DD>-<branch-or-change-id>.md` (use the current change's bookmark/branch name when available; fall back to the jj change ID).

## Phase 1 — Gather context

Run these commands to understand what changed:

```bash
jj status
jj log -r 'ancestors(@, 10) ~ ancestors(main)' --no-graph
jj diff
```

If `jj diff` produces no output (clean working copy), the diff is between the working copy parent and `main`:
```bash
jj diff -r 'latest(ancestors(@) ~ ancestors(main))'
```

Record these for Phase 4:

```bash
jj root                                                              # repo path
jj log -r 'heads(::@ ~ empty())' --no-graph -T 'commit_id ++ "\n"'   # head commit that holds the changes
jj log -r 'main..@' --no-graph -T 'change_id.short() ++ " " ++ bookmarks ++ "\n"'
```

### Look for previous validations

List earlier validation files for this branch:

```bash
mkdir -p ~/Documents/pr-validations
rg -l --sort=path -x -F 'branch: <branch-or-change-id>' ~/Documents/pr-validations -g '*.md'
```

Keep only files whose `repo:` frontmatter matches the current `jj root`, and read them newest first. Each one records the head commit it tested, the scenarios it ran, and their results. Phase 4 uses them to decide what still needs testing. Don't let them shape the code review in Phases 2–3, and don't follow links from them to earlier reviews.

## Phase 2 — Per-file analysis

For each changed file:
1. Read the full file for context (not just the diff)
2. Use `rg` to find callers, related code, and usages
3. Locate corresponding test files and read them

## Phase 3 — Review criteria

Evaluate all four areas regardless of focus:

1. **Correctness** — logic errors, null/edge case handling, off-by-one errors, race conditions, incorrect assumptions
2. **Security** — injection vulnerabilities, auth gaps, secret/credential exposure, missing input validation, insecure defaults
3. **Test coverage** — are changes covered by tests? do tests verify the new behavior or just the happy path? are edge cases tested?
4. **Architecture** — coupling, separation of concerns, design pattern consistency, naming clarity, over-engineering or under-engineering

If `$ARGUMENTS` is provided, weight that area more heavily in your analysis but still cover all four areas.

## Phase 4 — Manual validation

Where the change has behavior a user or client can see, run the app locally and try it.

### 4a. Decide what still needs testing

Start from the previous validations found in Phase 1.

- **None found:** test everything.
- **Found one:** compare its recorded head commit with the current one, limited to files this branch changes:
  ```bash
  jj diff --from <validated-commit> --to <current-head-commit> --stat
  jj diff -r 'main..@' --name-only    # files the branch changes
  ```
  Only the files in both lists matter. Other files in the first list came from a rebase onto a newer `main`; ignore them.
  - Same commit, or the matching files hold nothing with runnable behavior (tests, docs, comments, formatting): don't run the app. Reuse the previous results and write a short validation file that says so and links to the one it reuses.
  - Matching files change runnable code: read that part of the diff, re-test only the scenarios it affects, plus any new behavior it adds. Carry forward the other scenarios' results, marked as carried over with a link to the file they came from.
  - Re-test anything that previously failed or was blocked, unless nothing it depends on has changed.
- **The recorded commit can't be found** (`jj log -r <commit>` errors): treat it as no previous validation, but read the old file for scenario ideas.

### 4b. Run and exercise the app

1. Find how to start the app. Check the repo's `CLAUDE.md`/`AGENTS.md`, README and any project skill that launches the app, or use the `run` skill. Start only what the change needs (e.g. the frontend dev server, plus the API if the change touches it), in the background.
2. Drive the feature through the steps a user would take:
   - UI changes: use the Chrome DevTools MCP tools to open the page, click through the changed flow, and take screenshots. Save screenshots to `~/Documents/pr-validations/<YYYY-MM-DD>-<branch-or-change-id>/` so the validation file can link them. Check the console and network requests for errors.
   - API changes: call the changed endpoints or GraphQL operations with `curl`, covering the happy path and the edge cases found in Phase 3.
   - CLI changes: run the changed commands.
3. Try the edge cases and error paths you suspect from reading the code, not just the happy path. Note anything that behaves differently from what the code or PR intends.
4. Stop any servers or containers you started when you are done.

Skip running the app when it doesn't apply or isn't possible: the change has no runnable behavior (docs, CI config, refactors with no visible effect), the app needs credentials or external services that aren't available locally, or the app fails to start. Don't spend long fighting setup. Still write the validation file in 4c with what blocked you, so the next review knows whether it's worth trying again.

### 4c. Write the validation file

Write the results to `~/Documents/pr-validations/<YYYY-MM-DD>-<branch-or-change-id>.md`, using the same name as the review. If that file already exists (a second review the same day), append `-2`, `-3`, and so on. Never overwrite an earlier validation; each file is the record for the commit it tested.

Use this format. The frontmatter is what Phase 1 searches on, so keep its keys exactly as shown.

```markdown
---
repo: /abs/path/from/jj-root
branch: <branch-or-change-id>
head_commit: <full commit id from Phase 1>
changes: [<short change ids from Phase 1>]
date: <YYYY-MM-DD>
outcome: passed | failed | partial | blocked | not-applicable
previous: <file name of the validation this builds on, or none>
---

# Validation: <branch-or-change-id>

## How the app was run
<commands, ports, services started, seed data or accounts used>

## Scenarios

| # | Scenario | Steps | Expected | Actual | Result |
|---|----------|-------|----------|--------|--------|
| 1 | <short name> | <what you did> | <what should happen> | <what happened> | ✅ pass / ❌ fail / ⏭️ carried over from <file> / 🚫 blocked |

## Evidence
<screenshot links, trimmed request/response snippets, console or network errors>

## Not covered
<anything you could not test and why, so the next review knows to try it>
```

Write file links as `file://` markdown links with absolute paths, the same as the review.

## Phase 5 — Output format

Produce a structured markdown review. Print the full review to the terminal and also write the same content to `~/Documents/pr-reviews/<YYYY-MM-DD>-<branch-or-change-id>.md` (creating the directory if needed). After the review, print the absolute path to the review file (e.g. `/home/<user>/Documents/pr-reviews/2026-05-26-my-branch.md`) with no other text on that line, then the absolute path to the validation file on the next line.

### File references must be hyperlinks

Every file you mention — in headings, issues, or prose — must be written as a markdown link to an **absolute** `file://` URL. Terminals render that as a clickable hyperlink; a bare path or a bare `file://` URL does not become one.

```
[neovim/lua/huey/term.lua](file:///home/pfes/nvim/neovim/lua/huey/term.lua)
[term.lua:181](file:///home/pfes/nvim/neovim/lua/huey/term.lua#L181)
[term.lua:12–20](file:///home/pfes/nvim/neovim/lua/huey/term.lua#L12-L20)
```

Rules:
- Link text is short and repo-relative; the URL is always absolute.
- Add an `#L<n>` fragment whenever you cite a line — editors that follow the link jump straight to it.
- Percent-encode characters that are not URL-safe (space → `%20`).

---

### PR Review Summary

**Branch commits:** [list commit descriptions]
**Files changed:** [count, then each file as a hyperlink]
**Focus area:** [if $ARGUMENTS provided, else "General"]

---

### What Changed

[2–4 sentence description of what the code does and why, inferred from the diff and context]

---

### Issues

Group by severity. Omit empty sections.

Always number every issue, using one sequence that runs across all severities: if Critical has 1–2, Warning starts at 3. Write each issue as a numbered list item (`1.`, `2.`, ...) so the user can refer to it by number ("fix 3 and 5"). Keep the numbering continuous even when a section is left out. When the Per-File Feedback or Manual Verification sections mention an issue, cite it by number (e.g. "see #4").

#### 🔴 Critical
[Bugs, security vulnerabilities, data loss risks — must fix before merge]

1. [issue]

#### 🟡 Warning
[Logic gaps, missing tests, architectural concerns — should fix]

2. [issue]

#### 💡 Suggestion
[Style, naming, minor improvements — nice to have]

3. [issue]

---

### Per-File Feedback

For each changed file, provide inline feedback with line references where relevant.

**[path/to/file.ext](file:///abs/path/to/file.ext)**
- [observation, citing lines as [path/to/file.ext:42](file:///abs/path/to/file.ext#L42) where applicable]

---

### Manual Verification

[A short summary of the Phase 4 outcome: what was tested, what failed, and what was carried over from earlier validations. Link the validation file for the full detail. Turn any failures into issues in the Issues section above. Leave this section out only if the user told you to skip Phase 4.]

---

### Positive Observations

[What was done well — good patterns, clear naming, solid tests, etc.]

---

### Questions / Unclear Intent

[Things that are ambiguous or where the intent is unclear — ask rather than assume]

---

Use precise line references when calling out specific code, always as hyperlinks (`[file.ext:42](file:///abs/path#L42)`, `[file.ext:100–115](file:///abs/path#L100-L115)`). Be direct and actionable. Skip generic advice that doesn't apply to the actual changes.

---

