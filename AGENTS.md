
# FrickinGit - the git client for people who hate git

A minimal git gui for people who don't understand git and don't want to ever understand git. FrickinGit's job is to keep you up to date, help resolve conflicts as soon as possible, and get your stuff checked in without hassle.

**The detailed working spec is [DESIGN.md](DESIGN.md).** Where it and this file differ, DESIGN.md is more current.

## Philosophy

FrickingGit users don't want to hear about rebases, merges, fast forwarding, "staged" files, stashes, or anything that gets in the way of the basics: Getting the latest files from an origin, keeping your local files up to date, and getting your own changes pushed to a branch with as little fuss as possible. It's more or less an attempt to turn a remote git repo into a DropBox like system, with the occassional need to resolve file conflicts.

## Feature Set

* Grudging support of multiple local branches
- A simple "Get Latest" button that pulls from remote and automatically rebases local brances
- A simple conflict resolution system that makes it clear that you are chosing someone else's file or your file
- Simplified pre-commit error checking rules
- A file browser view that shows what files have been touched on the current branch


## Tech details

This will be a macOS-only app, written in Swift and using AppKit. It does not embed a git executable, it uses system git. 


## Top level design

One window per repo. Use the file menu to open repos by browsing to their folder. The app remembers recent repos, and if closed with repo windows open, will re-open those same windos if re-launched.


## Repo Window

Each repo window is divided into three main parts: A header that contains the controls the user needs, a footer with status information, and the middle, which will be a file browser showing the files changed by the user.

### Header controls

The header will contain:
* A drop down menu with all the user's local branches. Sorted by usage, most recently switched-to on the top.
- A "Make new branch" button. Will open a dialog to guide the user through creating a new local branch
- A "Get Latest" button. More on that later
- A "Upload Changes" button. This will push. More on that later
- A delete icon to delete the current branch (Only visible/enabled if not on the main branch)

### Main window contents

The main window pain will be a file browser showing all dirty files on the current branch. This will be a bit tricky because it will show the union of all files in commits on the branch, all files currently staged but not committed, and all uncommitted dirty files as well. We will use different color coded icons to differentiate these states for the power user, but the main thing is showing the user what files this branch has edited. The main pain will have toggle buttons to switch between a hierarchical view, and a flat list of edited files.

### Window footer

This will show more subtle status of the current selected file in the main file explorer pain

## The "Get Latest" Button

This button is where most of the "action" will take place. This button will:
* Pull latest from origin
- Rebase each local branch to latest on the main/master branch
- Guide the user through any conflict that happens as a result (more on that later)

This should also run automatically on a schedule, TBD

## The "Upload Changes" button

This button will push the current branch to origin. It should be smart and be disabled if the user is on the main branch, or there are no changes to push. It should probably invoke "get latest" before pushing, to give the user a last chance to resolve conflict. We should assume a force push, since the branches will be frequently rebased.

## Merge resolution

This tool is mainly aimed at artists or other users who don't want to deal with complex merge resolutions, so we're going to keep it simple. For each file in conflict, we're going to let them chose "theirs" or the other, but we're going to try to give them as much information as possible. We're going to show:
* When the last modification of their local file was
- Who made the change to the other file
- When the change was made to the other file
- The commit message from the change they are in conflict with

We also want to allow them to make a bulk-decision to accept theirs or the other for all files

## Error checking rules

We want to figure out a simple file format to enforce repo rules that the client will respect. Pre-commit hooks could do it, but I'm envisioning a simpler format. A dot file that can be checked into the repo root that has basic rules like "no commit on master", "no upper case file extensions", "no filenames with the following symbols". This will be something that will grow over time. The goal is to protect users from themselves and prevent common commit errors.

## Bulletproofness

We want this client to be bullet and artist proof. That means everything should try to auto-recover. A git lock file seems like it's stuck with no owner? Delete it!  Something in a weird state? Repair it! Git operation taking a long time? Monitor it and make sure its not blocked somehow. We want to paper over as many ways that git can fail as possible.

## Self-cleaning

We want to keep local branches from piling up, so we should have a periodic way to see if the upstream branch has been closed due to being merged, and make sure we clean up local branches.

