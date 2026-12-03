
purge-old-workflow-runs
=======================

For parameter description, see [`action.yaml`](action.yaml).

For how to use it, see
[this workflow](../../.github/workflows/wipe_old_workflow_runs.yaml).



"Wipe" vs. "purge" confusion
----------------------------

The example workflow for this called "wipe…" instead of "purge…"
because I renamed it after the action was published already.
When I added it to a project that already had an action named "prepare",
it was annoying to have to type an extra letter for tab completion just
to evade the file name of an action that I probably won't need to edit
for a very long time. This annoyance was likely to occurr in other projects
as well, because there are a lot of generic action names that start with
"p" (e.g. "pack", "pre-" + anything, "publish"), so I considered it a good
idea to rename the file to start with a less popular first letter.



Workflow runs stuch in an inconsistent state
--------------------------------------------

When the GitHub ARC (Actions Runner Controller) has a hickup and
[loses some progress notifications][gh-arc-incident-261202],
some workflow runs may be stuck in a broken state where they can neither
be canceled (because no job is still in progress)
nor deleted (because the workflow is not finished).

For this (hopefully rare) case, there is a cheat-code for the `older_than`
parameter: If it starts with `kill:` and then has a list
(separated by comma and/or space)
of workflow run IDs (e.g. `kill:321 654 987`), it force-cancels them.
You should then be able to delete them via the web UI,
or if you auto-cleanup canceled runs, the next cleanup will.

👍 Thanks a lot to [Naing Zwe Htut](https://github.com/Naingzwehtut)
for [suggesting this strategy][stuck-wfrun-fix-214695]!

  [gh-arc-incident-261202]: https://www.githubstatus.com/incidents/121bhnw0ptrb
  [stuck-wfrun-fix-214695]: https://github.com/orgs/community/discussions/214695







