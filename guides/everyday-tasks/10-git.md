# Git: everyday tasks

Short answers to the things people do most often with Git: committing, undoing, branching, merging, stashing and working with a remote such as GitHub.

## Set up Git and start a repository

```bash
git config --global user.name "Your Name"
git config --global user.email "you@example.com"
git config --global init.defaultBranch main

git init                                  # make the current folder a repository
git clone https://github.com/owner/repo.git
git clone --depth 1 https://github.com/owner/repo.git   # only the latest commit
```

## Stage and commit changes in Git

```bash
git status                     # what changed
git diff                       # changes not staged yet
git diff --staged              # changes that the next commit will hold
git add file.txt               # stage one file
git add -A                     # stage everything, also deletions
git add -p                     # choose parts of files
git commit -m "Describe the change"
git commit -am "Message"       # stage all tracked files and commit
```

## Undo the last commit in Git

Which command fits depends on whether the commit was pushed and whether you want to keep the changes.

```bash
git reset --soft HEAD~1        # remove the commit, keep its changes staged
git reset HEAD~1               # remove the commit, keep its changes as unstaged edits
git reset --hard HEAD~1        # remove the commit AND throw its changes away
git revert HEAD                # add a new commit that undoes the last one
```

Use `git revert` for a commit that is already pushed and shared, because it does not rewrite history. Use `git reset` only for commits that exist on your machine alone. After a `reset --hard` by mistake, `git reflog` shows the old commit so that `git reset --hard <hash>` brings it back.

## Change the last commit in Git

```bash
git commit --amend -m "Better message"     # change the message
git add forgotten.txt
git commit --amend --no-edit               # add a forgotten file to the last commit
```

Amending makes a new commit. Do not amend a commit that others already pulled.

## Discard changes and unstage files in Git

```bash
git restore file.txt               # throw away unstaged changes in a file
git restore .                      # in all files
git restore --staged file.txt      # unstage, keep the edits
git clean -n                       # show untracked files that would be deleted
git clean -fd                      # delete untracked files and folders
git checkout <hash> -- file.txt    # get a file as it was in an older commit
```

## Create, switch and delete branches in Git

```bash
git branch                         # list local branches, -a also lists remote ones
git switch -c feature              # create a branch and switch to it
git switch main                    # switch to an existing branch
git branch -m old-name new-name    # rename
git branch -d feature              # delete a merged branch, -D forces it
git push origin --delete feature   # delete it on the remote
```

Older Git versions use `git checkout -b feature` and `git checkout main`.

## Merge and rebase branches in Git

```bash
git switch main
git merge feature                  # bring feature into main
git merge --no-ff feature          # always make a merge commit
git merge --abort                  # give up a merge with conflicts

git switch feature
git rebase main                    # replay feature's commits on top of main
git rebase --continue              # after fixing a conflict
git rebase --abort
```

Merge keeps history as it happened. Rebase gives a straight line but rewrites commits, so rebase only branches that nobody else uses.

## Resolve a merge conflict in Git

Git marks the conflicting parts in the file:

```text
<<<<<<< HEAD
the line as it is on your branch
=======
the line as it is on the other branch
>>>>>>> feature
```

Edit the file so that it holds what you want, delete the three marker lines, then finish:

```bash
git status                     # lists files with conflicts
git add file.txt               # mark as resolved
git commit                     # or: git rebase --continue
git checkout --ours file.txt   # take your version of the whole file
git checkout --theirs file.txt # take the other version
```

## Work with a remote in Git: push, pull and fetch

```bash
git remote -v                              # show remotes
git remote add origin https://github.com/owner/repo.git
git push -u origin main                    # first push, remembers the upstream branch
git push                                   # later pushes
git fetch                                  # download new commits without changing your files
git pull                                   # fetch and merge
git pull --rebase                          # fetch and replay your commits on top
git push --force-with-lease                # overwrite the remote branch only if nobody else pushed
```

## Stash changes for later in Git

```bash
git stash                      # put uncommitted changes aside
git stash -u                   # also untracked files
git stash list
git stash pop                  # bring the latest stash back and drop it
git stash apply stash@{1}      # bring one back and keep it in the list
git stash drop
```

## Look at history in Git

```bash
git log --oneline --graph --decorate --all
git log -p file.txt                    # the changes of each commit to one file
git log --author="Ann" --since="2 weeks ago"
git log -S "functionName"              # commits that added or removed this text
git show <hash>                        # one commit
git blame file.txt                     # who last changed each line
git diff main..feature                 # what differs between two branches
```

## Ignore files in Git

List patterns in a file named `.gitignore` in the repository:

```text
node_modules/
build/
*.log
.env
!keep.log
```

A file that is already tracked stays tracked. Remove it from the repository but keep it on disk with `git rm --cached file`.

## Tag a release in Git

```bash
git tag v1.0.0                         # a lightweight tag
git tag -a v1.0.0 -m "Version 1.0.0"   # an annotated tag
git push origin v1.0.0                 # tags are not pushed by default
git push origin --tags
git tag -d v1.0.0                      # delete locally
```

## Copy one commit to another branch in Git

```bash
git switch main
git cherry-pick <hash>                 # apply that commit here
git cherry-pick <first>^..<last>       # a range of commits
```

## Combine several commits into one in Git

```bash
git rebase -i HEAD~3
```

An editor opens with the last three commits. Leave `pick` on the first line, change `pick` to `squash` (or `s`) on the others, save and close, then write the combined message. Another way without an editor: `git reset --soft HEAD~3` followed by `git commit -m "One message"`.

## Find the commit that broke something in Git

```bash
git bisect start
git bisect bad                 # the current commit is broken
git bisect good v1.0.0         # this older one worked
# Git checks out a commit in the middle. Test it, then say:
git bisect good                # or: git bisect bad
# repeat until Git names the first bad commit, then:
git bisect reset
```

## Recover lost commits in Git

`git reflog` lists where HEAD has been, also for commits that no branch points to any more.

```bash
git reflog
git switch -c rescued <hash>   # make a branch at a lost commit
git reset --hard <hash>        # or move the current branch back to it
```
