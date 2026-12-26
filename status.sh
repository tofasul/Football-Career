#!/data/data/com.termux/files/usr/bin/bash

clear

echo "======================================"
echo "       FOOTBALL CAREER STATUS"
echo "======================================"

echo ""
echo "[1] PROJECT LOCATION"
pwd

echo ""
echo "[2] GODOT PROJECT"

if [ -f project.godot ]; then
    echo "Project file: FOUND"
else
    echo "Project file: MISSING"
fi

echo ""
echo "[3] PROJECT STRUCTURE"

for folder in scenes scripts assets ui
do
    if [ -d "$folder" ]; then
        echo "$folder: FOUND ($(find "$folder" -type f | wc -l) files)"
    else
        echo "$folder: MISSING"
    fi
done

echo ""
echo "[4] GIT STATUS"

if git status --short --branch >/dev/null 2>&1; then

    echo "Git repository: FOUND"
    echo "Branch:"
    git branch --show-current

    echo ""
    echo "Working tree:"
    git status --short --branch

    echo ""
    echo "Latest commit:"
    git log -1 --oneline 2>/dev/null || echo "NO COMMITS"

    echo ""
    echo "Local changes:"
    git status --short | wc -l

    echo ""
    echo "Tracked files:"
    git ls-files | wc -l

else
    echo "Git repository: NOT FOUND"
fi

echo ""
echo "[5] GITHUB REMOTE"

git remote -v 2>/dev/null

echo ""
echo "[6] GITHUB CONNECTION"

if git remote get-url origin >/dev/null 2>&1; then
    if git ls-remote origin HEAD >/dev/null 2>&1; then
        echo "GitHub: CONNECTED"
    else
        echo "GitHub: CONNECTION FAILED"
    fi
else
    echo "GitHub remote: NOT CONFIGURED"
fi

echo ""
echo "[7] PROJECT FILE COUNTS"

for folder in scenes scripts assets ui
do
    if [ -d "$folder" ]; then
        echo "$folder:"
        find "$folder" -type f | head -20
    fi
done

echo ""
echo "======================================"
echo "          STATUS CHECK COMPLETE"
echo "======================================"

echo ""
echo "Copy this report and send it to ChatGPT."
