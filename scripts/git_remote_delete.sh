#!/usr/bin/env bash
set -euo pipefail
export LANG=C.UTF-8
export LC_ALL=C.UTF-8

# ============================================================
# 配置
# SINGLE          = 删除 BRANCH 指定的一个远程分支
# ALL_EXCEPT_MAIN = 删除所有远程分支，仅保留 main
# ============================================================
REMOTE_URL="${GIT_DELETE_REMOTE_URL:-https://vision-gitlab.inovance.com/firmwaregroup/fpga_modules/isp_bench_area/isp_bench_area_project.git}"
DELETE_MODE="${GIT_DELETE_MODE:-ALL_EXCEPT_MAIN}"
BRANCH="${GIT_DELETE_BRANCH:-10036273-main-patch-18772}"

# 1 = 列出待删除分支后输入 YES 确认；0 = 直接执行
CONFIRM_DELETE="${GIT_DELETE_CONFIRM:-1}"

TEMP_REPO=""
INTERRUPTED=0
CANCELLED=0

on_interrupt() {
    INTERRUPTED=1
    exit 130
}

cleanup() {
    local code=$?
    trap - EXIT INT TERM
    set +e
    echo
    if [[ -n "$TEMP_REPO" && -d "$TEMP_REPO" &&
          -f "$TEMP_REPO/.git_delete_owner" && "${TEMP_REPO##*/}" == git_delete_* ]]; then
        echo "正在删除临时 Git 仓库..."
        rm -rf -- "$TEMP_REPO"
    fi
    echo "===================================="
    if [[ "$INTERRUPTED" -eq 1 ]]; then
        echo "DELETE INTERRUPTED"
    elif [[ "$CANCELLED" -eq 1 ]]; then
        echo "DELETE CANCELLED"
    elif [[ "$code" -eq 0 ]]; then
        echo "SCRIPT SUCCESS"
    else
        echo "SCRIPT FAILED"
        echo "EXIT CODE: $code"
    fi
    echo "===================================="
    if [[ "$INTERRUPTED" -eq 0 && "${GIT_DELETE_NO_PAUSE:-0}" != 1 && -t 0 ]]; then
        read -r -p "按回车键关闭窗口..." _ || true
    fi
    exit "$code"
}
trap cleanup EXIT
trap on_interrupt INT TERM

command -v git >/dev/null 2>&1 || { echo "ERROR: 找不到 git 命令"; exit 1; }
case "$DELETE_MODE" in
    SINGLE|ALL_EXCEPT_MAIN) ;;
    *) echo "ERROR: DELETE_MODE 只能是 SINGLE 或 ALL_EXCEPT_MAIN"; exit 1 ;;
esac
[[ "$CONFIRM_DELETE" == 0 || "$CONFIRM_DELETE" == 1 ]] || {
    echo "ERROR: CONFIRM_DELETE 只能是 0 或 1"; exit 1;
}
if [[ "$DELETE_MODE" == SINGLE ]]; then
    # Preserve the original single-branch guard for main/master.
    [[ "$BRANCH" != main && "$BRANCH" != master ]] || {
        echo "ERROR: 单分支模式禁止删除主分支：$BRANCH"; exit 1;
    }
    git check-ref-format "refs/heads/$BRANCH" >/dev/null || {
        echo "ERROR: 分支名称非法：$BRANCH"; exit 1;
    }
fi

echo "===================================="
echo "Git Delete Remote Branch"
echo "REMOTE URL : $REMOTE_URL"
echo "MODE       : $DELETE_MODE"
echo "KEEP       : main"
echo "===================================="
echo "正在读取远程分支..."
if ! REMOTE_HEADS="$(git ls-remote --heads "$REMOTE_URL")"; then
    echo "ERROR: 无法访问远程仓库，请检查地址、网络及权限"
    exit 1
fi

declare -a DELETE_BRANCHES=()
declare -a DELETE_SHAS=()
while IFS=$'\t' read -r sha ref; do
    [[ "$ref" == refs/heads/* ]] || continue
    name="${ref#refs/heads/}"
    [[ "$name" == main ]] && continue
    if [[ "$DELETE_MODE" == SINGLE && "$name" != "$BRANCH" ]]; then
        continue
    fi
    DELETE_BRANCHES+=("$name")
    DELETE_SHAS+=("$sha")
done <<< "$REMOTE_HEADS"

COUNT="${#DELETE_BRANCHES[@]}"
if [[ "$COUNT" -eq 0 ]]; then
    if [[ "$DELETE_MODE" == SINGLE ]]; then
        echo "ERROR: 远程分支不存在：$BRANCH"
        exit 1
    fi
    echo "没有需要删除的远程分支，main 保留。"
    exit 0
fi

echo
echo "待删除远程分支，共 $COUNT 个："
for name in "${DELETE_BRANCHES[@]}"; do printf '  %s\n' "$name"; done
echo "main 不会被删除；标签和本地分支不受影响。"
if [[ "$CONFIRM_DELETE" == 1 ]]; then
    CONFIRM=""
    if ! read -r -p "确认删除以上分支请输入 YES：" CONFIRM; then
        echo "ERROR: 无法读取确认输入，未执行删除"
        exit 1
    fi
    CONFIRM="${CONFIRM%$'\r'}"
    if [[ "$CONFIRM" != YES ]]; then
        CANCELLED=1
        echo "已取消删除"
        exit 0
    fi
fi

TEMP_BASE="${TMPDIR:-/tmp}"
TEMP_REPO="$(mktemp -d "${TEMP_BASE%/}/git_delete_XXXXXX")"
: > "$TEMP_REPO/.git_delete_owner"
git -C "$TEMP_REPO" init -q
git -C "$TEMP_REPO" remote add origin "$REMOTE_URL"

SUCCESS_COUNT=0
FAILED_COUNT=0
for ((i=0; i<COUNT; i++)); do
    name="${DELETE_BRANCHES[$i]}"
    sha="${DELETE_SHAS[$i]}"
    ref="refs/heads/$name"
    # Defence in depth: main is never sent in a deletion refspec.
    [[ "$name" != main ]] || { echo "ERROR: main entered deletion list"; exit 1; }
    echo
    echo "[$((i + 1))/$COUNT] 正在删除：$name"
    # Refuse deletion if somebody updated the branch after the preview.
    if git -C "$TEMP_REPO" push --force-with-lease="$ref:$sha" origin ":$ref"; then
        SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
    else
        FAILED_COUNT=$((FAILED_COUNT + 1))
        echo "ERROR: 删除失败：$name（请检查权限、保护规则或分支是否已更新）"
    fi
done

echo
echo "正在确认删除结果..."
if ! REMAINING_HEADS="$(git ls-remote --heads "$REMOTE_URL")"; then
    echo "ERROR: 无法读取远程仓库，删除结果尚未确认"
    exit 1
fi
REMAINING_COUNT=0
while IFS=$'\t' read -r sha ref; do
    [[ "$ref" == refs/heads/* ]] || continue
    name="${ref#refs/heads/}"
    [[ "$name" == main ]] && continue
    if [[ "$DELETE_MODE" == ALL_EXCEPT_MAIN || "$name" == "$BRANCH" ]]; then
        echo "仍存在的分支：$name"
        REMAINING_COUNT=$((REMAINING_COUNT + 1))
    fi
done <<< "$REMAINING_HEADS"

echo "===================================="
echo "DELETE SUMMARY"
echo "MODE       : $DELETE_MODE"
echo "DELETED    : $SUCCESS_COUNT"
echo "FAILED     : $FAILED_COUNT"
echo "REMAINING  : $REMAINING_COUNT"
echo "KEEP       : main"
echo "===================================="
[[ "$FAILED_COUNT" -eq 0 && "$REMAINING_COUNT" -eq 0 ]] || exit 1
echo "DELETE SUCCESS"
