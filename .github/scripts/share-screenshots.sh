#!/bin/bash
# Puts JPEG copies of the screenshots (1280 wide) on the ci-screenshots branch, under
# runs/<run id>/, so agents whose network can't reach artifact storage can read them with git.
# Only ever appended to, never rewritten. Used by the Build and Screenshots workflows.
# Environment: RUN_ID, SHA.
set -e
mkdir -p small
python3 - <<'PY'
import json, os, shutil
# Preserve the Apple TV and iPhone names. Prefix iPad shots so both mobile walks can coexist.
for folder, image_prefix, text_prefix in (
    ("screenshots", "", ""),
    ("screenshots/iphone", "", "iphone-"),
    ("screenshots/ipad", "ipad-", "ipad-"),
):
    path = os.path.join(folder, "manifest.json")
    m = json.load(open(path)) if os.path.exists(path) else []
    for test in m:
        for i, a in enumerate(test.get("attachments", [])):
            name = a.get("suggestedHumanReadableName", a["exportedFileName"]).split("_")[0]
            ext = os.path.splitext(a["exportedFileName"])[1].lower()
            # Screenshots become small JPEGs; text (failure details) is kept; recordings are left out.
            if ext == ".png":
                shutil.copy(os.path.join(folder, a["exportedFileName"]), os.path.join("small", image_prefix + name + ".png"))
            elif ext == ".txt":
                shutil.copy(os.path.join(folder, a["exportedFileName"]), os.path.join("small", f"{text_prefix}{name}-{i}.txt"))
PY
for f in small/*.png; do [ -e "$f" ] || continue; sips -s format jpeg -s formatOptions 80 -Z 1280 "$f" --out "${f%.png}.jpg" >/dev/null || true; rm "$f"; done
cp standin.log small/ 2>/dev/null || true
cp screenshots/*-summary.json small/ 2>/dev/null || true
cp screenshots/*.ips small/ 2>/dev/null || true
cp app-size.txt small/ 2>/dev/null || true
git config user.name "github-actions[bot]"
git config user.email "41898282+github-actions[bot]@users.noreply.github.com"
dir="runs/$RUN_ID"
if git fetch --depth 1 origin ci-screenshots 2>/dev/null; then
  git worktree add shots-branch FETCH_HEAD
  git -C shots-branch checkout -b ci-screenshots
else
  git worktree add --detach shots-branch
  git -C shots-branch checkout --orphan ci-screenshots
  git -C shots-branch rm -rfq .
fi
mkdir -p "shots-branch/$dir"
# Always leave a note, so a run that never reached the simulator (a build error) shows too.
ls small/*.jpg >/dev/null 2>&1 || echo "No screenshots: the build or the walk-through didn't start. See the run's log." > small/no-screenshots.txt
cp small/* "shots-branch/$dir/"
git -C shots-branch add runs
git -C shots-branch commit -qm "Screenshots for run $RUN_ID ($SHA)"
git -C shots-branch push origin ci-screenshots
