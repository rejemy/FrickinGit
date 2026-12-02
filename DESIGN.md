# FrickinGit — Design Document

**Status:** Draft 1 (revised with first answers) · 2026-12-01
**Scope:** v1 of the app, plus ideas parked for later.

AGENTS.md holds the pitch and philosophy. This document is the working spec: what the user sees, what each button does, and which git commands run underneath.

---

## 1. Goals and non-goals

**Goals**

- Someone with no git knowledge can: get a repo onto their Mac, stay up to date, make a branch, save (commit) work, and upload it for review.
- Conflicts show up **as early as possible**, ideally before anyone has done more than a few minutes of work on a contested file.
- Nothing the user does in the app can lose their work. Every destructive step has a backup and an undo path.
- The app recovers from broken git states by itself whenever it can.

**Non-goals**

- Exposing git concepts: rebase, merge, staging, stash, fast-forward, detached HEAD, reflog. These exist only under the hood.
- Being a full git client. Anything unusual is done on the command line by someone who knows git.
- Line-by-line merge editing. Conflicts are resolved by choosing a whole file (with a "power user" escape hatch to an external merge tool).
- Working on other people's branches, or several people sharing one branch (see §15).

---

## 2. Vocabulary

The UI uses only the words in the left column.

| UI word | Meaning | Git underneath |
|---|---|---|
| **Main** | The shared, official version of the project | `origin/main` (or `master`, `develop`…; see §12) |
| **Branch** | Your own private copy of the project where you make one piece of work | A local branch with **exactly one commit** on top of main |
| **Save to Branch** | Save your changes into your branch | `git add` + `git commit --amend` (squash) |
| **Uncommitted changes** | Edits on disk you haven't saved to your branch yet | Working tree changes (we never use the staging area) |
| **Get Latest** | Bring in everyone else's changes from main | fetch + rebase every local branch onto `origin/main` |
| **Upload** | Send your branch to the server so it can be reviewed | `git push --force-with-lease` |
| **Conflict** | You and someone else both changed the same file | Rebase conflict |
| **Discard** | Throw away your uncommitted changes to a file | `git restore` (old version goes to a backup first) |
| **Lock** | Tell everyone you're editing a file so they don't | `git lfs lock` |

---

## 3. The branch model: one branch = one change

This is the core idea that keeps everything else simple.

1. **Main is read-only.** The user never commits to main. Local `main` is just a mirror of `origin/main` and is moved to match it on every Get Latest.
2. **A branch is always exactly one commit on top of the latest main.** The first Save to Branch creates that commit. Every later Save to Branch amends it.
3. **Get Latest rebases that one commit onto the new main.** Because there's only one commit, each conflicting file is decided **once**, not once per historical commit.
4. **Upload force-pushes the branch.** Since branches are rewritten all the time, every push is a (safe) force push.
5. **When the branch's changes land in main, the branch disappears** (§10).

### What happens to the commit message

Because the branch is one commit, its message describes the whole piece of work ("Redo hero sword textures"). The Save to Branch dialog pre-fills the current message; the user can edit it or leave it.

### Branches made outside the app

If the app finds a local branch with several commits on top of main (made by someone on the command line), it squashes them into one at the next Get Latest, joining their messages. A backup ref is written first (§11), so nothing is lost.

### Branch names

The New Branch dialog asks for a plain description ("Hero sword redesign"). The app turns that into a valid branch name with the prefix from the rules file, e.g. `jeremy/hero-sword-redesign`. The user sees the description everywhere; the real branch name appears only in the footer and tooltips.

---

## 4. File states

Every file in the file list has one of two main states:

| State | Meaning | Icon (draft) |
|---|---|---|
| **Changed (uncommitted)** | Different on disk from what's in your branch's commit | Orange dot |
| **Changed (committed)** | Part of your branch's commit, no further edits on disk | Blue dot |

A file that's committed **and** has further uncommitted edits shows as uncommitted; its tooltip says "Also in your commit."

Each file also has a **change kind**: added, modified, deleted, or renamed (small glyph next to the name).

And it can carry **badges** for early warnings (§9):

- ⚠️ **Also being edited** by someone else on another branch
- ⬇️ **Changed on main** since your branch was last updated. Get Latest will bring it in (and may conflict)
- 🔒 **Locked** by you or by someone else

**Upload state** is per branch, not per file, and shows in the header next to the branch name: *Not uploaded* · *Uploaded* · *Changed since upload*.

---

## 5. The repo window

One window per repo. The same repo can't be open in two windows; opening it again brings the existing window forward.

### 5.1 Header

| Control | Behavior |
|---|---|
| **Branch menu** | All local branches, most recently used first. Each shows its description, upload state, and a badge if it needs attention (needs updating, conflicts waiting). Main is always at the bottom, listed separately. |
| **New Branch** | Opens the New Branch dialog (§6.2). |
| **Save to Branch** | Opens the Save to Branch dialog (§6.4). Disabled when there are no uncommitted changes. On main it becomes "Make a Branch for These Changes" (§6.4). |
| **Get Latest** | Runs Get Latest (§6.6). Shows a badge with the number of incoming changes found by background checks, e.g. "Get Latest (12)". |
| **Upload** | Runs Upload (§6.7). Disabled on main, or when there's nothing new to upload. |
| **Delete Branch** | Trash icon. Hidden on main. Asks for confirmation (§6.8). |

### 5.2 File list (middle)

Shows the **union** of committed files (branch commit vs. main) and uncommitted files (disk vs. branch commit), including new untracked files.

- Toggle between **tree** and **flat list**.
- Columns: name, state, change kind, badges, modified date, size.
- **Space bar** opens Quick Look on the selected file. Artists check images this way.
- **Double-click** opens the file in its default app.
- **Context menu:** Open · Reveal in Finder · Quick Look · Discard Changes · Remove from Branch · Ignore · Lock/Unlock.
- When the list is empty: "No changes on this branch yet. Edit files in the project folder and they'll show up here."

The list updates live via FSEvents (debounced), so edits made in Photoshop appear within a second or two.

### 5.3 Footer

For the selected file: state in plain words ("You changed this and haven't saved it to your branch"), last modified time, size, whether it's stored in LFS, who else is editing it, and the last person to change it on main (with date).

With nothing selected: a branch summary. "Branch `jeremy/hero-sword` · 4 files changed · Last Get Latest 2 hours ago · Main has 12 new changes."

### 5.4 Banners

A thin bar under the header for situations that need action:

- "You're on main. Changes made here need a branch before they can be saved. **[Make a Branch]**"
- "Alice is also editing `hero.psd`. **[Details]**"
- "This branch needs updating. Click Get Latest."
- "Can't reach the server. **[Diagnose]**"

---

## 6. User actions

### 6.1 Open / Clone a repo, and first-run setup

**File → Open Repository…** picks a folder. If the folder isn't a git repo (or is inside one, or contains several), the app says so clearly.

**File → Clone Repository…** asks for a URL ("paste the link your lead gave you") and a destination folder, clones with progress, then opens the window.

**First-run checks** (and on every repo open, cheaply):

1. **Git exists and works.** `/usr/bin/git` is a stub that pops up an "install Command Line Tools" dialog if the tools are missing. Detect this first (`xcode-select -p`, or check for a real git binary) and show our own explanation before triggering it. Check the minimum git version (§14.1). A preference allows pointing at another git, e.g. Homebrew.
2. **Identity.** If `user.name` / `user.email` aren't set, ask for them once and set them globally.
3. **Server access.** A quick `git ls-remote` with prompts disabled. On failure, show the "Connection doctor" (§12.5).
4. **Git LFS.** The app ships its own `git-lfs` (§14.1). If the repo uses LFS (`.gitattributes` has `filter=lfs`), install it into the repo (`git lfs install --local`).
5. **Repo health check** (§12.3).

The app remembers recent repos (File → Open Recent) and reopens the windows that were open at quit.

### 6.2 New Branch

Dialog: description text field, preview of the real branch name, and, if there are uncommitted changes, a choice:

- **Bring my uncommitted changes to the new branch** (the default, and the only option on main: this is the "oops, I started working on main" rescue)
- **Save them to the current branch first** (opens the Save to Branch dialog, then creates the new branch)

Steps: fetch → create the branch from the latest `origin/main` → carry over the changes if asked (the same mechanism as Get Latest, so conflicts are handled the same way) → switch to it.

New branches always start from the **latest** main, never from whatever the current branch is.

### 6.3 Switch branch

Picking a branch from the menu switches to it. If there are uncommitted changes, a dialog asks what to do with them:

- **Save Them Here, Then Switch**: opens the Save to Branch dialog for the current branch; switches after saving. (Not offered on main, since main can't be saved to.)
- **Bring Them With Me**: the changes move to the branch you're switching to and stay uncommitted there. If that branch also changed some of the same files, it's handled with the normal conflict screen (§7), using the same mechanism as Get Latest.
- **Cancel**

The dialog lists the files involved, so it's obvious what's being moved or saved. The same dialog appears anywhere else the app has to leave a branch that has uncommitted changes (Delete Branch, self-cleaning).

If the target branch was left un-updated because of conflicts during an earlier Get Latest, the conflict screen opens right after switching.

Before switching, check whether any files that will change on disk are open in another app (§12.6).

### 6.4 Save to Branch

The button and dialog are called **Save to Branch**, not Commit: friendlier for artists, and it says where the changes go. (Git's word still appears in the file states, "Changed (committed)", see §17.)

The Save to Branch dialog:

- A list of uncommitted files with checkboxes, **all checked by default**. Unchecking a file leaves it uncommitted (not saved to the branch). This is a quiet way to skip temp files without teaching anyone about staging.
- A message box, pre-filled with the branch's current message (or the branch description, for the first commit).
- A **Save to Branch** button.

On save, the app:

1. Runs the **rules check** (§13) on the checked files. Errors block; warnings ask "Save anyway?"
2. Writes a backup ref of the old branch commit (§11).
3. Adds the checked files and creates or amends the single branch commit.

**On main:** Save to Branch isn't allowed. The button reads **"Make a Branch for These Changes"** and opens New Branch with "bring my changes" pre-selected.

### 6.5 Discard, Remove from Branch, Ignore

- **Discard Changes** (uncommitted files): puts the file back the way it is in your branch's commit. Modified files are backed up first; new untracked files are **moved to the Trash** rather than deleted. Confirmation shows the file list.
- **Remove from Branch** (committed files): puts the file back to main's version and amends the branch commit right away, so the file drops out of the branch. Backed up first; confirmation required.
- **Ignore**: adds the path (or a pattern like `*.tmp`, offered as a choice) to the repo's local ignore list (`.git/info/exclude`). Team-wide ignores belong in `.gitignore`, which is managed by leads outside the app.

### 6.6 Get Latest

The most important button.

1. **Fetch** from origin (with prune), showing progress.
2. **Update local main** to match `origin/main`.
3. **Update every other local branch** in the background, without touching files on disk (§14.3). Branches that would conflict are left as they are and flagged "needs updating". Their conflicts are handled when the user switches to them.
4. **Update the current branch**, including any uncommitted changes:
   - Work out the new version of the branch commit and of the uncommitted changes on top of the new main.
   - If anything conflicts, open the **conflict screen** (§7). Nothing on disk changes until every conflict is decided.
   - **Cancel** at any point leaves everything exactly as it was before Get Latest.
5. **Check for open files**: if any file about to change is open in another app, ask the user to close it or skip (§12.6).
6. **Apply**: update files on disk, pull LFS content, refresh the file list.
7. Refresh early-warning info (§9).

After this, the user's uncommitted changes are still uncommitted, and their committed changes are still committed. Get Latest never commits on the user's behalf.

### 6.7 Upload

Enabled when on a branch with something new to upload (branch commit differs from the last uploaded one, or there are uncommitted changes).

1. **Uncommitted changes?** Ask: **Save and Upload** (opens the Save to Branch dialog) · **Upload Without Them** · **Cancel**.
2. **Get Latest** for the current branch, so conflicts are dealt with now and not by a reviewer.
3. **Rules check** on the whole branch commit (§13).
4. **Push** with an explicit force-with-lease against the last SHA *we* uploaded (§14.4). If the server's branch changed under us (someone else pushed to it), stop and explain. Never overwrite.
5. **Offer the pull request link**: "Uploaded! **[Open Pull Request]**". The URL comes from the push output when the server prints one (GitHub and GitLab do), otherwise it's built from the remote URL:

   | Host | New pull request URL |
   |---|---|
   | GitHub | `https://<host>/<owner>/<repo>/pull/new/<branch>` |
   | GitLab | `https://<host>/<group>/<repo>/-/merge_requests/new?merge_request[source_branch]=<branch>` |
   | Azure DevOps | `https://dev.azure.com/<org>/<project>/_git/<repo>/pullrequestcreate?sourceRef=<branch>` |

   Host detection is by remote URL, with a rules-file override for self-hosted servers on custom domains.

### 6.8 Delete Branch

- A confirmation dialog states what's at stake: "This branch has 4 changed files that were never uploaded."
- If the branch was ever uploaded, the dialog has a checkbox: **☐ Also delete it on the server**. Unchecked by default. The checkbox's note says what it does: "This also closes its pull request." It's hidden when the branch was never uploaded or the server branch is already gone.
- Switches to main first. If there are uncommitted changes, the dialog from §6.3 appears, with **Discard Them** (backed up) in place of saving, since the branch is going away.
- Writes a backup ref, then deletes the local branch.
- If the checkbox was ticked: `git push origin --delete <branch>` with force-with-lease against the last SHA we uploaded (§14.4), so a branch someone else pushed to isn't deleted out from under them. If that fails (offline, or the server branch changed), the local delete still stands; say so and offer **Try Again**.
- Releases the branch's LFS locks (§9.3).

---

## 7. Conflict resolution

Shown as a sheet over the repo window. Nothing on disk changes until the user clicks **Finish**. **Cancel** backs out completely.

### 7.1 Layout

One row per conflicting file:

| Your version | | Their version |
|---|---|---|
| Thumbnail (Quick Look) | | Thumbnail (Quick Look) |
| Last changed by you: Tuesday 3:41 PM | | Changed by **Alice Chen**, yesterday 11:02 AM |
| | | "Repainted sword hilt for new lighting" (+2 earlier changes) |
| **[Keep Mine]** | | **[Use Theirs]** |

- **Bulk buttons:** **Keep All Mine** · **Use All Theirs**.
- **Compare:** opens both versions side by side in Quick Look, or Reveal both in Finder (temp copies).
- **Power users:** "Open in Merge Tool" for text files (FileMerge via `opendiff`, or the user's configured `git mergetool`).
- **Special cases with their own wording:**
  - *They deleted it, you changed it:* **Keep Mine** · **Delete It**
  - *You deleted it, they changed it:* **Use Theirs** · **Delete It**
  - *Both added a file at the same path:* treated like a normal conflict.

Text files that both sides changed **in different places** merge automatically and never show up here. Only real overlaps do.

### 7.2 Nothing is thrown away

Whichever version loses is saved to recovery (§11). A note at the bottom of the sheet says: "The versions you don't pick are kept for 30 days in **Recovered Files**."

### 7.3 One decision per file

The current branch can have both a commit and uncommitted changes, so a file can conflict in both. The user still decides once: **Mine** means "the version of this file on my disk right now"; **Theirs** means main's version. The app applies that choice to both layers.

### 7.4 Ours vs theirs

During a rebase, git's `--ours` is the branch being rebased onto (main) and `--theirs` is the user's commit, the reverse of what you'd expect. The UI never uses these words, and the mapping lives in one well-tested function (§14.5).

---

## 8. Get Latest automation (background work)

The current branch's files are **never** changed on disk without a click. Rewriting files that are open in Photoshop or Maya is how work gets lost.

| What | When | Touches disk? |
|---|---|---|
| Fetch + analyze (incoming changes, overlap, locks) | Every N minutes (default 5, set in rules file / prefs), on app activation, on window open | No |
| Update main and *other* local branches when conflict-free | After each background fetch | No (ref-only updates) |
| Update the current branch | When the user clicks Get Latest | Yes |

**Decided:** there is no "apply automatically" mode, not even opt-in. The current branch's files change only when the user clicks Get Latest. The button's badge and notifications do the nudging.

**Notifications** (macOS notification center, opt-out in prefs):

- "Main has changes to 2 files you're editing. Get Latest to deal with them now."
- "Alice started editing `hero.psd`, which you're also editing."
- "Your branch *Hero sword redesign* was merged. Cleaned up."

---

## 9. Early warnings

Getting conflicts early is the whole point, so the app looks for trouble well before Get Latest.

### 9.1 Incoming changes on main

After every fetch, compare the files changed on `origin/main` since the current branch's base against the files the user has touched. Matches get the ⬇️ badge and a banner. Get Latest's button shows the count of incoming changes.

### 9.2 Someone else is editing the same file

Changes don't hit main until they're merged, which can be days after someone starts. To catch them earlier:

- After each fetch, for each remote branch updated within the last N days (default 14), list the files it changes relative to main.
- Intersect with the files the user has touched on **any** of their local branches.
- Matches get the ⚠️ badge: "Also being edited by **Alice Chen** on *alice/armor-pass* (2 hours ago)."

Cost: one `git diff --name-only` per remote branch, cached by the branch's tip SHA, so only branches that moved are rechecked.

This only sees work that's been **uploaded**. That's another reason to nudge people to upload early and often (§15: maybe a "Share Progress" upload).

### 9.3 File locking (LFS)

For files that can't be merged (PSD, FBX, Maya scenes, Unity scenes), warnings aren't enough. Locks are the real fix:

- If the repo marks file types as lockable (`lockable` in `.gitattributes`), git-lfs makes them read-only on disk until locked.
- Context menu **Lock** / **Unlock**. Header shows "You have 3 files locked."
- When the user starts editing a lockable file that **someone else** has locked (detected via FSEvents + `git lfs locks`), warn immediately: "`hero.psd` is locked by Alice. Your changes will conflict with hers."
- Locks are released automatically when the branch is merged and cleaned up (§10), or when the branch is deleted (with confirmation).

Server support: GitHub and GitLab support LFS locking. **Azure DevOps (Azure Repos) reportedly doesn't** (to be verified). Anything Azure-specific beyond hiding the commands is deferred (§15). On servers without locking, hide the Lock commands and rely on overlap warnings (§9.2). Detect support with a `git lfs locks` call at repo open and cache the result.

---

## 10. Self-cleaning

After each fetch (with prune), for each local branch:

| Situation | Action |
|---|---|
| Branch was uploaded, its server branch is now gone, and nothing has changed locally since the last upload | **Merged or closed.** Write a backup ref, delete the local branch, release its locks, notify. If the user was on it, switch to main and bring any uncommitted changes along (they'll get the "Make a Branch for These Changes" banner). |
| After rebasing, the branch's commit is empty (its changes are already in main) | **Merged.** Same as above. |
| Server branch is gone, but the branch has changes that were never uploaded | **Ask:** "*Hero sword redesign* was closed on the server, but you have changes that weren't uploaded. Keep the branch or delete it?" |
| Branch was never uploaded | Leave alone. |

Note: you can't detect "merged" with git's ancestry checks when the server squash-merges pull requests, because the branch commit never appears in main. That's why the server branch disappearing, and the branch becoming empty, are the signals.

---

## 11. The safety net: backups and recovery

**Rule: no operation in this app can destroy work without a backup.**

- **Backup refs.** Before any operation that rewrites or deletes a branch (Save to Branch, Get Latest, Remove from Branch, Delete Branch, self-cleaning), write `refs/frickingit/backup/<branch>/<timestamp>` pointing at the old commit. Before overwriting uncommitted work (Discard, conflict "Use Theirs", Get Latest apply), snapshot the working tree into a commit and back that up too.
- **Recovered Files window** (Window menu). Lists backups by date and operation ("Before Get Latest, Tue 3:41 PM"), lets the user browse files in each and **Restore** a file or a whole branch.
- **Retention:** 30 days, then pruned in the background. (LFS objects referenced only by backups get pruned with them.)
- **Discarded untracked files go to the macOS Trash.**

Later: an "Undo last Get Latest" button built on the same backups.

---

## 12. Bulletproofing

### 12.1 One operation at a time

All git commands for a repo go through a **per-repo serial queue**. The background fetch and a button click can never overlap. Read-only commands run with `GIT_OPTIONAL_LOCKS=0` (equivalent to `--no-optional-locks`), so even `git status` doesn't take the index lock.

### 12.2 Stale lock files

If `.git/index.lock` (or another `*.lock` in `.git`) exists and our queue isn't running anything:

1. Check for any running `git` process whose working directory is in this repo.
2. If there is none, or the lock is older than 10 minutes and its process is gone, delete the lock and log it.

Also handle this during operations: on "Unable to create ….lock: File exists", do the check above and retry once.

### 12.3 Repo health check

On window open, and after any failed operation:

| Found | Fix |
|---|---|
| Rebase / merge / cherry-pick / revert in progress (`.git/rebase-merge`, `MERGE_HEAD`, …) | Back up, then abort it. (Our own operations never leave these behind, see §14.3, so this was made by something else or by a crash.) |
| Detached HEAD | If a branch points at this commit, switch to it. Otherwise make a rescue branch ("Recovered work, <date>") and switch to it. |
| Commits on local main that aren't on `origin/main` | Move them to a new branch ("Changes made on main") and reset main. |
| Branch with several commits on top of main | Squash (§3). |
| Missing `origin` remote | Explain; offer to set it. |
| Shallow or partial clone | Note it; usually fine. |
| LFS used but not installed in this repo | `git lfs install --local`. |
| Files whose names differ only by case | Explain which ones (macOS can't hold both) and point to the rules file. |

### 12.4 Hung operations

- Every git process runs with progress output where possible (`--progress`). The runner watches output and CPU time.
- No output and no CPU for 2 minutes → show "This is taking a long time… **[Keep Waiting]** **[Stop]**". Stopping kills the process, then runs the health check.
- Progress bars for fetch, clone, push, LFS transfers.

### 12.5 Authentication never hangs

A git subprocess waiting on a password prompt nobody can see is the #1 cause of "it's stuck".

- `GIT_TERMINAL_PROMPT=0`. Git never prompts on a terminal.
- `GIT_ASKPASS` / `SSH_ASKPASS` point to a small helper in the app bundle that shows a native password dialog, with "Save in Keychain".
- SSH: `-o BatchMode=yes` for background fetches (fail instead of prompt), `-o StrictHostKeyChecking=accept-new` so first connections don't hang on a host-key question.
- HTTPS uses git's `osxkeychain` credential helper, which ships with Apple's git.
- Host-specific advice in the Connection doctor:
  - **GitHub:** HTTPS needs a personal access token, not the account password. SSH keys go in Settings → SSH keys.
  - **GitLab:** same pattern (personal access token, or SSH key in Preferences).
  - **Azure DevOps:** HTTPS with a personal access token (Git Credential Manager if IT has installed it). SSH URLs look different (`ssh.dev.azure.com:v3/<org>/<project>/<repo>`), and Azure only accepts RSA keys, so "Make a key for me" must make an RSA key for Azure remotes.
- **Connection doctor:** when the server can't be reached, run checks and explain in plain words: no network, server unreachable, wrong password/token, SSH key missing or not added to the server (with "Copy my public key" and "Make a key for me"), VPN needed.

### 12.6 Files open in other apps

Before changing files on disk (Get Latest apply, Switch Branch, Discard, Use Theirs), check whether any of those files are open in another app (`lsof` on those specific paths). If so: "`hero.psd` is open in Photoshop. Close it first, or it may overwrite the new version. **[Try Again]** **[Continue Anyway]**".

### 12.7 Files changed during an operation

Record modification times of all affected files at the start of an operation. If any change before the apply step (the user saved in Photoshop mid-Get Latest), stop and start over rather than overwrite the newer save.

### 12.8 Built-in protections (always on)

- Never commit to, or push to, main or any protected branch.
- Never push without an explicit lease (§14.4).
- Never commit two paths that differ only by case.
- Never commit a file over the server's hard limit (GitHub: 100 MB) unless it's in LFS.
- Never commit files inside `.git`, and warn on `.DS_Store` and other OS junk.

---

## 13. Rules file

A file at the repo root, read **from `origin/main`** (`git show origin/main:<file>`), not from the user's working copy. Users can't loosen rules by editing it on their branch.

**Name:** `.frickingit`
**Format:** JSON5. Foundation can read it natively (`JSONDecoder.allowsJSON5`), so no third-party dependency is needed, and it allows comments and trailing commas, which leads will want.
**Editing:** by hand, in a text editor, by whoever sets up the repo. The app has no rules editor. It reads the file, and if the file is broken it shows the parse error (line and column) in a banner and falls back to the built-in protections (§12.8) only. The example below doubles as the documentation, so every option gets a comment.

```json5
{
  version: 1,

  // Which branch is "main". Default: whatever origin/HEAD points to.
  mainBranch: "main",

  // Prefix for new branch names. {user} = short name from git user.name.
  branchPrefix: "{user}/",

  // Background fetch interval in minutes (0 = off).
  autoFetchMinutes: 5,

  // How far back to look for other people's branches when warning about overlaps.
  overlapLookbackDays: 14,

  rules: {
    protectedBranches: ["main", "release/*"],

    // Each rule can be "error" (blocks saving) or "warning" (asks first).
    lowercaseExtensions: "error",
    windowsSafeNames: "error",          // no <>:"|?* , no trailing dots/spaces, no CON/PRN/etc.
    forbiddenCharacters: { chars: "#%&", level: "warning" },
    maxPathLength: { length: 200, level: "error" },
    maxFileSizeMB: { size: 50, level: "error", unlessLFS: true },
    requireLFS: { patterns: ["*.psd", "*.fbx", "*.png", "*.wav"], level: "error" },
    forbiddenPaths: [
      { pattern: "Library/**", message: "Unity's Library folder is generated. Don't add it to your branch." },
      { pattern: "*.tmp" },
    ],
    restrictedPaths: [
      { pattern: "Source/**", message: "Code changes go through engineering.", level: "warning" },
    ],
  },
}
```

The rules engine is a list of small Swift types, each implementing `check(files) -> [Violation]`, so new rules are cheap to add. Messages are written for artists: what's wrong, why, and how to fix it ("Rename `Hero.PNG` to `Hero.png`. **[Rename It For Me]**" where possible).

Rules run on **Save to Branch** (checked files only) and on **Upload** (whole branch commit).

---

## 14. Implementation notes

### 14.1 Git

- Use system git. Minimum version **2.40** (needed for `git merge-tree --write-tree --merge-base`). If the installed git is older, explain and point to Homebrew git or a Command Line Tools update.
- **Bundled git-lfs.** git itself is the system's, but `git-lfs` ships inside the app (universal binary, MIT license) because Apple's git doesn't include it. `GitRunner` puts the app's helper directory at the front of `PATH`, so git finds our `git-lfs` for `git lfs …` and the LFS filters. Caveat: LFS hooks and filter config in the repo call `git-lfs` by name, so command-line git outside the app needs its own `git-lfs` installed. If it's already installed system-wide and new enough, prefer the system one. If the user's own git-lfs is missing, the hooks error on the command line, which only affects people who use the command line, and they can install it.
- Every invocation goes through one `GitRunner` that sets the environment (§12.5), `LC_ALL=C` for parseable output, `-c core.quotepath=off`, and uses machine-readable formats (`-z`, `--porcelain=v2`, `--format` with `%x00` separators).
- Never rely on the user's git config for behavior. Pass `-c` overrides where it matters (`pull.rebase`, `rebase.autoStash`, `commit.gpgsign`, `core.editor=true`, …).

### 14.2 App structure (AppKit)

- `AppDelegate` → `RepoWindowController` per repo (exists).
- `Repo` model object per window: owns the `GitRunner`, the serial operation queue, FSEvents watcher, cached status, and publishes changes to the UI.
- Header, file list (`NSOutlineView`, used for both tree and flat modes), footer and conflict sheet as separate view controllers.
- Not sandboxed: the app runs system git on arbitrary folders. Distribute signed and notarized, outside the Mac App Store.

### 14.3 Updating branches without leaving half-finished git states

Don't use `git rebase` directly. It leaves the repo mid-rebase on disk when conflicts happen, which is exactly the broken state we want to avoid. Do the merge in memory instead:

**Other (non-current) branches** have no files on disk:

```
new_tree = git merge-tree --write-tree --merge-base=<old base> origin/main <branch>
  → clean:     git commit-tree <new_tree> -p origin/main   (keep original author/date/message)
               git update-ref refs/heads/<branch> <new> <old>
  → conflicts: leave branch alone, mark "needs updating"
```

**Current branch** (commit **B** on old base, uncommitted state **W**):

1. Snapshot the working tree as a commit **W** on top of **B** using a temporary index (`GIT_INDEX_FILE=… git add -A` → `write-tree` → `commit-tree`). The real index and the files on disk are untouched. Write backup refs for B and W.
2. `merge-tree` **B** onto `origin/main` → **B′** tree + conflict list.
3. `merge-tree` **W** onto **B′** (merge base B) → **W′** tree + conflict list.
4. Show the union of conflicts. Resolve each by picking whole blobs from the chosen side, applying the one decision to both layers (§7.3). Build final trees.
5. Check open files (§12.6) and modification times (§12.7).
6. Apply: create commit B′, move the branch ref, `git read-tree --reset -u <W′>` to update disk, then `git reset` (mixed) so the index matches B′ and the user's changes show as uncommitted again. Then `git lfs checkout` / `pull` for LFS content.

Cancel at any step before 6 = nothing happened. A crash during step 6 is recoverable from the backup refs. This needs a **spike** to prove it out early, especially around untracked files, deletions, renames and LFS pointers.

### 14.4 Force-with-lease done right

Plain `git push --force-with-lease` compares against `origin/<branch>`, which **our own background fetch keeps updating**. That makes the lease useless. Instead, store the SHA we last uploaded per branch and pass it explicitly:

```
git push --progress --force-with-lease=refs/heads/<branch>:<last-uploaded-sha> origin <branch>:refs/heads/<branch>
```

(For the very first upload, expect the branch not to exist: `--force-with-lease=refs/heads/<branch>:`.)

### 14.5 Conflict sides

With the merge-tree approach, stage 2 / stage 3 correspond to the two arguments we pass, so the confusing rebase inversion is avoided. Still, keep the "mine/theirs → blob" mapping in one function with unit tests covering modify/modify, modify/delete, delete/modify, add/add and rename cases.

### 14.6 Testing

A test harness that builds throwaway repos (a bare "server" plus two clones, "me" and "Alice") in a temp directory and scripts scenarios: concurrent edits, binary conflicts, deleted files, stale locks, mid-rebase repos, squash-merged branches, server branch deletions. Every bug that hits a real user becomes a scenario here.

### 14.7 Git command map (cheat sheet)

| Action | Commands |
|---|---|
| Status (uncommitted) | `git status --porcelain=v2 -z --untracked-files=all` |
| Committed files | `git diff --name-status -z <base> HEAD`, base = `git merge-base HEAD origin/main` |
| Fetch | `git fetch --prune --progress origin` |
| Main branch name | `git symbolic-ref refs/remotes/origin/HEAD` (rules file overrides) |
| Commit (first) | `git add -A -- <paths>` → `git commit -m <msg>` |
| Commit (later) | `git add -A -- <paths>` → `git commit --amend -m <msg>` |
| New branch | `git switch --no-track -c <name> origin/main` (plus carry-over, §6.2) |
| Discard (tracked) | `git restore --source=HEAD --staged --worktree -- <path>` |
| Remove from branch | `git restore --source=<base> --staged --worktree -- <path>` → `git commit --amend --no-edit` |
| Ignore | append to `.git/info/exclude` |
| Upload | see §14.4, then `git branch --set-upstream-to=origin/<name>` |
| Gone branches | `git for-each-ref --format='%(refname:short)%00%(upstream:track)' refs/heads` → `[gone]` |
| Overlap scan | `git for-each-ref --sort=-committerdate refs/remotes/origin` → per branch `git diff --name-only -z $(git merge-base origin/main X) X` |
| "Their" change info | `git log -1 --format='%an%x00%aI%x00%s' <base>..origin/main -- <path>`; count with `git rev-list --count` |
| Locks | `git lfs locks --json`, `git lfs lock <path>`, `git lfs unlock <path>` |
| Rules file | `git show origin/main:.frickingit` |

---

## 15. Out of scope for v1 / later ideas

- **Working on a teammate's branch** ("Get Alice's branch"), or several people sharing a branch. v1 assumes one owner per branch; force-with-lease stops us from clobbering if that assumption breaks.
- **History view** of main ("what changed today, and who did it").
- **Undo last Get Latest** button (the backups already make it possible).
- **"Share Progress"**: upload without opening a PR, to make overlap warnings (§9.2) work sooner. Maybe this is just what Upload is.
- **Pull request status in the app** (needs per-host APIs and tokens).
- **Submodules.** v1 detects them and runs `git submodule update --init --recursive` after Get Latest, but doesn't manage them.
- **Menu bar extra** showing status across all repos.
- **A lock substitute for Azure DevOps.** If Azure Repos really has no LFS locking, a lightweight "I'm editing this" signal of our own (for example, an early upload that the overlap scan picks up). Deferred until there's a real Azure repo full of unmergeable binaries.
- **Image diff** for conflicts (side-by-side, onion skin) beyond Quick Look.

---

## 16. Decisions so far

| Question | Decision |
|---|---|
| UI framework | AppKit only, no SwiftUI (window and menu customization). |
| Commits | Manual, through the Save to Branch dialog. Never automatic. |
| Branch shape | Always squashed to one commit on top of main. |
| File states | Changed (committed) and Changed (uncommitted). |
| Uncommitted changes when switching branches | Dialog: save them here, or bring them to the new branch (§6.3). |
| Git hosting | GitHub, GitLab, Azure DevOps. |
| Git LFS | Used. `git-lfs` is bundled in the app (§14.1). |
| Background updates | Never change the current branch's files without a click (§8). |
| Commit button name | **Save to Branch** (§6.4). |
| Deleting a branch | Confirmation dialog, with an unchecked "Also delete it on the server" checkbox when the branch was uploaded (§6.8). |
| Rules file | `.frickingit` at the repo root, JSON5 (§13). |
| Rules editing | Hand-edited text file. No in-app editor (§13). |
| Azure DevOps file locking | Deferred (§9.3, §15). |
| Minimum macOS | 15 (Sequoia). |

## 17. Open questions

1. **File state names.** With the button now called Save to Branch, should the file states follow, e.g. "Saved to branch" / "Not saved yet" instead of "Changed (committed)" / "Changed (uncommitted)"? Same for the "3 uncommitted" status pill.
