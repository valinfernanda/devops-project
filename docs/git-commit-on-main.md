# Oops: I worked on `main` locally by accident

You forgot to create a branch, so your change went onto `main` **on your laptop**.
You can't push it: `main` on GitHub is protected by the ruleset (every change must go through a pull request).

The fix is always the same idea: **move your work to a branch, then put local `main` back to GitHub's version.**
The result is exactly as if you had created the branch from the start.

---

## How to recognize it

You'll see one or more of these messages:

| Command | Message | Meaning |
|---|---|---|
| `git status` | `Your branch is ahead of 'origin/main' by 1 commit.` | your `main` has a commit GitHub doesn't have |
| `git status` | `Your branch and 'origin/main' have diverged` | your `main` has a commit, **and** GitHub's `main` has a newer one |
| `git push` | `GH013: Repository rule violations found for refs/heads/main` | the ruleset refused a direct push to `main` |
| `git pull --ff-only` | `fatal: Not possible to fast-forward, aborting.` | local and GitHub `main` went different ways |

### What do "ahead", "behind" and "diverged" mean?

`git status` compares your local `main` with `origin/main` (your laptop's copy of GitHub's `main`, refreshed by `git fetch`).
`X` = a commit only on your laptop, `C` = a commit only on GitHub (for example a PR merged meanwhile).

| `git status` says | Laptop `main` | GitHub `main` | Meaning | `git pull --ff-only` |
|---|---|---|---|---|
| `up to date with 'origin/main'` | `A ─ B` | `A ─ B` | same | nothing to do |
| `behind 'origin/main' by 1 commit` | `A ─ B` | `A ─ B ─ C` | laptop is missing `C` | ✅ works (just moves forward) |
| `ahead of 'origin/main' by 1 commit` | `A ─ B ─ X` | `A ─ B` | GitHub is missing `X` | nothing to pull; `X` must go through a PR |
| `have diverged` | `A ─ B ─ X` | `A ─ B ─ C` | **both** have a commit the other doesn't | ❌ fails |

**Diverged** means "split into two directions". Both histories were the same up to `B`, then each got a different commit:

```
              ┌─ X    (only on your laptop)
A ─ B ────────┤
              └─ C    (only on GitHub)
```

Git can't simply move forward anymore, because it would have to combine `X` and `C`. That's why `--ff-only` stops
with an error instead of silently creating a merge commit on your `main`.

> Tip: `git status` only knows what GitHub looked like at your **last** `git fetch`.
> Run `git fetch origin` first, then `git status`, to see the real situation.

---

## Which case are you in?

| Case | Situation | What happens to your change |
|---|---|---|
| **1** | You **edited** files on `main` but did **not** commit yet | keep it, move it to a branch |
| **2** | You **committed** on `main` and you **want to keep** the commit | keep it, move it to a branch |
| **3** | You **committed** on `main` but you **don't need** it (an experiment) | throw it away |

> ⚠️ Before any case, run `git status`. In cases 2 and 3 you'll use `git reset --hard`, which **deletes uncommitted changes**.
> If `git status` shows changed files you want to keep, commit them first (they become part of case 2).

---

## Case 1: edited on `main`, not committed yet

**Steps**
1. Create a branch from where you are. Uncommitted changes come along automatically.
2. Commit on the new branch.
3. Push the branch and open a pull request.

**Commands**
```bash
git switch -c feature/my-change
```
```bash
git add -A
git commit -m "Describe the change"
```
```bash
git push -u origin feature/my-change
```

Local `main` was never touched, so nothing else to fix.

---

## Case 2: committed on `main`, want to keep it

**Steps**
1. Check there's nothing uncommitted.
2. Create a branch from where you are. Your commit `X` is now safe on that branch.
3. Go back to `main`.
4. Download GitHub's latest state.
5. Reset local `main` to GitHub's `main`. `X` disappears from `main` (it still lives on the branch).
6. Check that `main` now matches GitHub.
7. Go to the branch, push it, open a pull request.
8. After the PR is merged: update `main` and delete the branch.

**Commands**
```bash
git status                       # must say: nothing to commit, working tree clean
```
```bash
git switch -c feature/my-change  # X comes along on the new branch
```
```bash
git switch main
```
```bash
git fetch origin
```
```bash
git reset --hard origin/main     # local main = GitHub main
```
```bash
git log --oneline -3             # top commit must match GitHub's main; X must not be here
```
```bash
git switch feature/my-change
git push -u origin feature/my-change
```
Then on GitHub: **Compare & pull request** → base `main` ← compare `feature/my-change` → **Create pull request** →
wait for the 7 checks ✅ → **Squash and merge** → **Delete branch**.

```bash
git switch main
git pull --ff-only               # works now: local main is only behind
git branch -D feature/my-change  # -D because a squash merge doesn't look "merged" to Git
```

---

## Case 3: committed on `main`, don't need it

**Steps**
1. Check there's nothing uncommitted you want to keep.
2. Download GitHub's latest state.
3. Reset local `main` to GitHub's `main`. Your commit is discarded.

**Commands**
```bash
git status
```
```bash
git fetch origin
```
```bash
git reset --hard origin/main
```

---

## Rules to remember

- **Never** try to force-push `main` (`git push --force`). The ruleset blocks it, and it would rewrite shared history.
- `git reset --hard origin/main` only changes **your laptop**. GitHub is not affected.
- A commit you moved to a branch is safe: `reset --hard` on `main` does not touch other branches.
- Prevention: start every task with `git switch main && git pull --ff-only && git switch -c <branch-name>`.

Related: [github-handbook.md](github-handbook.md) Part 5 (P5, P6) and Part 2.6 (restore vs reset vs revert).
