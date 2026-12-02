#!/usr/bin/env bash
set -euo pipefail
export LANG=C.UTF-8
export LC_ALL=C.UTF-8
# print long git output (the file list) at once, no pager waiting for a key
export GIT_PAGER=cat

# This script is in scripts/ of the project; the project root is the folder above it
# (beside isp_color_bench/, tb/, pic/), wherever the script is started from.
REMOTE_URL="${COMMON_PUSH_REMOTE_URL:-https://vision-gitlab.inovance.com/firmwaregroup/fpga_modules/isp_bench_area/isp_bench_area_project.git}"
TARGET_BRANCH="main"
REVIEWER_USERNAME="周扬-10036273"
VERSION_RELATIVE_PATH="isp_color_bench/isp_color_register.sv"
VERSION_PARAMETER="ISP_VERSION_NUMBER"
# merge request by GitLab push options: 1 = yes, 0 = no, auto = yes unless the remote is GitHub
CREATE_MR="${COMMON_PUSH_CREATE_MR:-auto}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
VERSION_FILE="$PROJECT_ROOT/$VERSION_RELATIVE_PATH"
cd "$PROJECT_ROOT"

TEMP_ROOT=""
GIT_DIR_PATH=""
VERSION=""
UPDATE_DESCRIPTION=""
OLD_BRANCH_SHA=""
DELETED_OLD_BRANCH=0

cleanup() {
    local code=$?
    trap - EXIT
    set +e
    echo
    if [[ -n "$TEMP_ROOT" && -d "$TEMP_ROOT" ]]; then
        if [[ "$code" -eq 0 && -f "$TEMP_ROOT/.common_push_owner" && "${TEMP_ROOT##*/}" == common_push_* ]]; then
            rm -rf -- "$TEMP_ROOT"
        else
            echo "LOCAL RECOVERY REPOSITORY: $GIT_DIR_PATH"
            if [[ "$DELETED_OLD_BRANCH" -eq 1 ]]; then
                echo "The previous remote branch was deleted. Local commits are retained."
                echo "Previous commit: $OLD_BRANCH_SHA (refs/recovery/previous)"
                echo "New commit: refs/heads/$BRANCH"
            fi
        fi
    fi
    if [[ "$code" -eq 0 ]]; then
        echo "SCRIPT SUCCESS"
    else
        echo "SCRIPT FAILED: $code"
    fi
    if [[ "${COMMON_PUSH_NO_PAUSE:-0}" != 1 && -t 0 ]]; then
        read -r -p "Press Enter to close..." _ || true
    fi
    exit "$code"
}
trap cleanup EXIT

# All Git writes are confined to the temporary repository, not the project's .git.
g() {
    git --git-dir="$GIT_DIR_PATH" --work-tree="$PROJECT_ROOT" "$@"
}

# the version file as UTF-8: files saved as GBK (ANSI) by Windows editors are converted
version_text() {
    if iconv -f UTF-8 -t UTF-8 "$VERSION_FILE" >/dev/null 2>&1; then
        cat "$VERSION_FILE"
    elif iconv -f GBK -t UTF-8 "$VERSION_FILE" 2>/dev/null; then
        :
    else
        echo "ERROR: $VERSION_FILE is neither UTF-8 nor GBK" >&2
        return 1
    fi
}

read_version() {
    local line="" raw="" hex="" description="" count=0
    local pattern="^[[:space:]]*parameter[[:space:]]+${VERSION_PARAMETER}[[:space:]]*=[[:space:]]*32[[:space:]]*'[[:space:]]*[hH][[:space:]]*([0-9A-Fa-f_]+)[[:space:]]*;[[:space:]]*//[[:space:]]*(.*)$"
    [[ -f "$VERSION_FILE" ]] || { echo "ERROR: Missing version file: $VERSION_FILE"; return 1; }
    command -v iconv >/dev/null 2>&1 || { echo "ERROR: Missing command: iconv"; return 1; }

    # Remove block comments while preserving same-line // release notes.
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%$'\r'}"
        line="${line#$'\xEF\xBB\xBF'}"
        if [[ "$line" =~ $pattern ]]; then
            count=$((count + 1))
            raw="${BASH_REMATCH[1]}"
            description="${BASH_REMATCH[2]}"
            hex="${raw//_/}"
            [[ "$hex" =~ ^[0-9A-Fa-f]{8}$ ]] || {
                echo "ERROR: $VERSION_PARAMETER must contain exactly 8 hexadecimal digits"; return 1;
            }
            description="${description#"${description%%[![:space:]]*}"}"
            description="${description%"${description##*[![:space:]]}"}"
            [[ -n "$description" ]] || { echo "ERROR: The // release note is empty"; return 1; }
            hex="${hex^^}"
            VERSION="0x${hex:0:4}_${hex:4:4}"
            UPDATE_DESCRIPTION="$description"
        fi
    done < <(version_text | awk '
        {
            rest=$0; out=""
            while (length(rest)) {
                if (in_block) {
                    p=index(rest,"*/")
                    if (!p) { rest=""; break }
                    rest=substr(rest,p+2); in_block=0; out=out " "; continue
                }
                b=index(rest,"/*"); s=index(rest,"//")
                if (s && (!b || s<b)) { out=out rest; rest=""; break }
                if (b) { out=out substr(rest,1,b-1) " "; rest=substr(rest,b+2); in_block=1; continue }
                out=out rest; rest=""
            }
            print out
        }
    ')
    [[ "$count" -eq 1 ]] || {
        echo "ERROR: Expected one parameter $VERSION_PARAMETER with a same-line // note in $VERSION_RELATIVE_PATH; found $count"; return 1;
    }
}

remote_head() {
    local ref="$1" info=""
    info="$(git ls-remote --heads "$REMOTE_URL" "$ref")" || return 1
    printf '%s' "${info%%$'\t'*}"
}

stage_project_files() {
    local path=""
    local -A ignored=()
    g ls-files --cached --ignored --exclude-standard --full-name -z -- . > "$TEMP_ROOT/ignored.nul"
    g ls-files --cached --others --exclude-standard --full-name -z -- . > "$TEMP_ROOT/candidates.nul"
    while IFS= read -r -d '' path; do ignored["$path"]=1; done < "$TEMP_ROOT/ignored.nul"
    : > "$TEMP_ROOT/selected.nul"
    while IFS= read -r -d '' path; do
        # All file types, including shell scripts, follow .gitignore.
        # Ignored paths retain the target branch version.
        [[ "${ignored["$path"]-}" == 1 ]] && continue
        printf '%s\0' "$path" >> "$TEMP_ROOT/selected.nul"
    done < "$TEMP_ROOT/candidates.nul"
    if [[ -s "$TEMP_ROOT/selected.nul" ]]; then
        git --literal-pathspecs --git-dir="$GIT_DIR_PATH" --work-tree="$PROJECT_ROOT" \
            add -A --pathspec-from-file="$TEMP_ROOT/selected.nul" --pathspec-file-nul
    fi
}

for tool in git awk mktemp; do
    command -v "$tool" >/dev/null 2>&1 || { echo "ERROR: Missing command: $tool"; exit 1; }
done
read_version
BRANCH="release/${VERSION}"
BRANCH_REF="refs/heads/$BRANCH"
COMMIT_MESSAGE="$VERSION $UPDATE_DESCRIPTION"
MR_TITLE="$VERSION"
MR_DESCRIPTION="$UPDATE_DESCRIPTION"
if [[ -n "$REVIEWER_USERNAME" ]]; then
    # Literal backslash-n is decoded by GitLab. Push options cannot contain LF.
    MR_DESCRIPTION+="\n\n/request_review @$REVIEWER_USERNAME"
fi
if [[ "$CREATE_MR" == auto ]]; then
    if [[ "$REMOTE_URL" == *github.com* ]]; then CREATE_MR=0; else CREATE_MR=1; fi
fi
git check-ref-format "$BRANCH_REF" >/dev/null
[[ "$BRANCH" != "$TARGET_BRANCH" ]] || { echo "ERROR: Version branch cannot be the target branch"; exit 1; }

echo "===================================="
echo "PROJECT PUSH"
echo "PROJECT ROOT : $PROJECT_ROOT"
echo "VERSION FILE : $VERSION_FILE"
echo "VERSION      : $VERSION"
echo "UPDATE NOTE  : $UPDATE_DESCRIPTION"
echo "BRANCH       : $BRANCH -> $TARGET_BRANCH"
echo "REMOTE URL   : $REMOTE_URL"
echo "MERGE REQUEST: $([[ "$CREATE_MR" == 1 ]] && echo created by push options || echo not created)"
echo "EXCLUDE      : .gitignore matches (shell scripts are eligible)"
echo "===================================="

BASE_COMMIT="$(remote_head "refs/heads/$TARGET_BRANCH")"
[[ -n "$BASE_COMMIT" ]] || { echo "ERROR: Target branch does not exist: $TARGET_BRANCH"; exit 1; }
OLD_BRANCH_SHA="$(remote_head "$BRANCH_REF")"
if [[ -n "$OLD_BRANCH_SHA" ]]; then
    echo "远程分支已存在：$BRANCH"
    echo "确认后，将先删除该分支，再从最新 $TARGET_BRANCH 创建并推送。"
    CONFIRM=""
    if ! read -r -p "确认覆盖请输入 YES，其他输入取消：" CONFIRM; then
        echo "CANCELLED: Confirmation input is unavailable"; exit 1
    fi
    CONFIRM="${CONFIRM%$'\r'}"
    [[ "$CONFIRM" == YES ]] || { echo "CANCELLED: Remote branch was not changed"; exit 1; }
fi

TEMP_BASE="${TMPDIR:-/tmp}"
TEMP_ROOT="$(mktemp -d "${TEMP_BASE%/}/common_push_XXXXXX")"
: > "$TEMP_ROOT/.common_push_owner"
git init -q "$TEMP_ROOT/repository"
GIT_DIR_PATH="$TEMP_ROOT/repository/.git"
g remote add origin "$REMOTE_URL"

# Fetch the target tree and commit history without checking files out.
g fetch --no-tags --depth=1 origin "refs/heads/$TARGET_BRANCH"
BASE_COMMIT="$(g rev-parse --verify 'FETCH_HEAD^{commit}')"
if [[ -n "$OLD_BRANCH_SHA" ]]; then
    g fetch --no-tags --depth=1 origin "$BRANCH_REF:refs/recovery/previous"
    [[ "$(g rev-parse refs/recovery/previous)" == "$OLD_BRANCH_SHA" ]] || {
        echo "ERROR: The existing branch changed after confirmation. Run again."; exit 1;
    }
fi
g update-ref "$BRANCH_REF" "$BASE_COMMIT"
g symbolic-ref HEAD "$BRANCH_REF"
g read-tree "$BASE_COMMIT"
stage_project_files

# A branch must never claim a version not actually present in its committed tree.
LOCAL_VERSION_HASH="$(g hash-object --path="$VERSION_RELATIVE_PATH" "$VERSION_FILE")"
STAGED_VERSION_HASH="$(g rev-parse --verify ":$VERSION_RELATIVE_PATH" 2>/dev/null || true)"
[[ "$STAGED_VERSION_HASH" == "$LOCAL_VERSION_HASH" ]] || {
    echo "ERROR: Version file was excluded or its staged content differs. Check .gitignore."; exit 1;
}
if g diff --cached --quiet; then
    echo "ERROR: No changes to commit. Existing remote branch was not deleted."
    exit 1
fi
echo "Files to commit:"
g -c core.quotePath=false diff --cached --name-status
g commit -m "$COMMIT_MESSAGE"
[[ "$(g rev-parse HEAD^)" == "$BASE_COMMIT" ]] || { echo "ERROR: Incorrect commit parent"; exit 1; }

# Complete all local work before deleting any remote branch.
[[ "$(remote_head "refs/heads/$TARGET_BRANCH")" == "$BASE_COMMIT" ]] || {
    echo "ERROR: Target branch changed during preparation. Run again."; exit 1;
}
if [[ -n "$OLD_BRANCH_SHA" ]]; then
    echo "Deleting confirmed existing remote branch: $BRANCH"
    g push --force-with-lease="$BRANCH_REF:$OLD_BRANCH_SHA" origin ":$BRANCH_REF"
    DELETED_OLD_BRANCH=1
fi

# Empty expected SHA requires the branch still to be absent, preventing a race.
if [[ "$CREATE_MR" == 1 ]]; then
    echo "Pushing version branch and creating merge request..."
    MSYS2_ARG_CONV_EXCL='merge_request.description=' g push --force-with-lease="$BRANCH_REF:" \
        -o merge_request.create \
        -o merge_request.target="$TARGET_BRANCH" \
        -o merge_request.title="$MR_TITLE" \
        -o merge_request.description="$MR_DESCRIPTION" \
        -o merge_request.remove_source_branch \
        origin "$BRANCH_REF:$BRANCH_REF"
else
    echo "Pushing version branch (no merge request)..."
    g push --force-with-lease="$BRANCH_REF:" origin "$BRANCH_REF:$BRANCH_REF"
fi
NEW_COMMIT="$(g rev-parse HEAD)"
[[ "$(remote_head "$BRANCH_REF")" == "$NEW_COMMIT" ]] || {
    echo "ERROR: Remote branch verification failed"; exit 1;
}
echo "===================================="
echo "PUSH SUCCESS"
echo "VERSION      : $VERSION"
echo "UPDATE NOTE  : $UPDATE_DESCRIPTION"
echo "MERGE REQUEST: $([[ "$CREATE_MR" == 1 ]] && echo "$BRANCH -> $TARGET_BRANCH" || echo "not created, merge $BRANCH -> $TARGET_BRANCH by hand")"
echo "COMMIT       : $NEW_COMMIT"
echo "===================================="
