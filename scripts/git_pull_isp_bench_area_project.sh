#!/usr/bin/env bash
# The whole script is one { } block: bash reads all of it before running, so the pull
# can overwrite this file (with the remote version) while it runs.
{
set -euo pipefail
export LANG=C.UTF-8
export LC_ALL=C.UTF-8

# ============================================================
# 配置
# ============================================================
REMOTE_URL="${GIT_PULL_REMOTE_URL:-https://vision-gitlab.inovance.com/firmwaregroup/fpga_modules/isp_bench_area/isp_bench_area_project.git}"
BRANCH="${GIT_PULL_BRANCH:-main}"

# ============================================================
# 工程目录：本脚本在工程的 scripts/ 下，工程根目录是它的上一级
# ============================================================
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$PROJECT_ROOT"

# 本地有、远端没有的工程文件，删除前移到这里（与 scripts/ 同级，不归档，.gitignore 里有 backup/）
BACKUP_NAME="backup"
BACKUP_DIR="$PROJECT_ROOT/$BACKUP_NAME/pull_$(date +%Y%m%d_%H%M%S)"

TEMP_REPO=""
TEMP_LIST=""

# ============================================================
# 退出处理
# ============================================================
cleanup()
{
    EXIT_CODE=$?
    trap - EXIT
    set +e

    echo

    if [ -n "${TEMP_REPO:-}" ] && [ -d "$TEMP_REPO" ]; then
        echo "正在删除临时 Git 仓库..."
        rm -rf -- "$TEMP_REPO"
    fi
    if [ -n "${TEMP_LIST:-}" ] && [ -d "$TEMP_LIST" ]; then
        rm -rf -- "$TEMP_LIST"
    fi

    echo
    echo "===================================="

    if [ "$EXIT_CODE" -eq 0 ]; then
        echo "PULL SUCCESS"
    else
        echo "PULL FAILED"
        echo "EXIT CODE: $EXIT_CODE"
    fi

    echo "===================================="
    echo "本地 .git：不保留"
    echo

    if [ "${GIT_PULL_NO_PAUSE:-0}" != 1 ] && [ -r /dev/tty ]; then
        read -r -p "按回车键关闭窗口..." _ < /dev/tty
    fi

    exit "$EXIT_CODE"
}

trap cleanup EXIT

# ============================================================
# 显示信息
# ============================================================
echo "===================================="
echo "Git Pull Script"
echo "===================================="
echo "PROJECT ROOT  : $PROJECT_ROOT"
echo "REMOTE URL    : $REMOTE_URL"
echo "REMOTE BRANCH : $BRANCH"
echo "===================================="
echo

# ============================================================
# 检查 Git 和工程目录
# ============================================================
if ! command -v git >/dev/null 2>&1; then
    echo "ERROR: 找不到 git 命令"
    exit 1
fi

# 工程根目录必须是 scripts/ 的上一级，防止把盘符根目录之类的地方当成工程
if [ "$PROJECT_ROOT" = "/" ] || [ ! -d "$PROJECT_ROOT/scripts" ]; then
    echo "ERROR: 工程根目录不对：$PROJECT_ROOT（本脚本应放在工程的 scripts/ 下）"
    exit 1
fi

# ============================================================
# 删除本地已有 .git
# ============================================================
if [ -e "$PROJECT_ROOT/.git" ]; then
    echo "检测到本地 .git，正在删除..."
    rm -rf -- "$PROJECT_ROOT/.git"
    echo "本地 .git 已删除"
    echo
fi

# ============================================================
# 检查远程仓库
# ============================================================
echo "正在检查远程仓库..."

if ! git ls-remote "$REMOTE_URL" HEAD >/dev/null 2>&1; then
    echo "ERROR: 无法访问远程仓库"
    echo "请检查网络、GitLab 地址、账号和权限"
    exit 1
fi

echo "远程仓库访问正常"
echo

# ============================================================
# 检查远程分支
# ============================================================
echo "正在检查远程分支：$BRANCH"

REMOTE_BRANCH_INFO="$(git ls-remote --heads "$REMOTE_URL" "refs/heads/$BRANCH")"

if [ -z "$REMOTE_BRANCH_INFO" ]; then
    echo "ERROR: 远程分支不存在：$BRANCH"
    exit 1
fi

echo "远程分支存在"
echo

# ============================================================
# 创建临时目录
# ============================================================
TEMP_BASE="${TMPDIR:-/tmp}"
TEMP_REPO="$(mktemp -d "${TEMP_BASE%/}/git_pull_XXXXXX")"

if [ ! -d "$TEMP_REPO" ]; then
    echo "ERROR: 创建临时目录失败"
    exit 1
fi

echo "临时目录：$TEMP_REPO"
echo

# ============================================================
# 浅克隆远端分支
# ============================================================
echo "正在拉取 origin/$BRANCH ..."
echo

git clone --depth=1 --single-branch --branch "$BRANCH" "$REMOTE_URL" "$TEMP_REPO"

echo
echo "远程代码拉取完成"
echo

# ============================================================
# 记下远端的文件清单，再删除临时仓库中的 .git
# ============================================================
TEMP_LIST="$(mktemp -d "${TEMP_BASE%/}/git_pull_list_XXXXXX")"
git -C "$TEMP_REPO" ls-files -z > "$TEMP_LIST/remote.nul"
rm -rf -- "$TEMP_REPO/.git"

# ============================================================
# 将远端代码复制到工程根目录
#
# 远端存在的文件：
#   新文件  -> 添加
#   同名文件 -> 覆盖
#
# 本地有、远端没有的文件：
#   被 .gitignore 忽略的（local_paths.do、sim_libs.do、仿真结果等）-> 保留
#   其余（远端已删除或改名的工程文件）-> 移到 backup/pull_<时间>/ 后从工程中删除
#   规则和 push 脚本一致：没被 .gitignore 忽略的文件都算工程文件
# ============================================================
echo "正在更新本地工程..."
echo

cp -a "$TEMP_REPO/." "$PROJECT_ROOT/"

echo "本地工程更新完成"
echo

# 本地没被忽略的文件（.gitignore 已是远端的版本），减去远端清单，就是要删除的文件
git init -q "$TEMP_LIST/index"
git --git-dir="$TEMP_LIST/index/.git" --work-tree="$PROJECT_ROOT" \
    ls-files --others --exclude-standard -z > "$TEMP_LIST/local.nul"

declare -A REMOTE_FILES=()
while IFS= read -r -d '' path; do REMOTE_FILES["$path"]=1; done < "$TEMP_LIST/remote.nul"

DELETE_COUNT=0
while IFS= read -r -d '' path; do
    # backup/ 不是工程文件，即使 .gitignore 里漏写了也不动
    [[ "$path" == "$BACKUP_NAME"/* ]] && continue
    [[ "${REMOTE_FILES["$path"]-}" == 1 ]] && continue
    if [ "$DELETE_COUNT" -eq 0 ]; then
        echo "远端没有、已从本地删除的文件（备份到 ${BACKUP_DIR#$PROJECT_ROOT/}/）："
    fi
    mkdir -p -- "$BACKUP_DIR/$(dirname -- "$path")"
    mv -- "$PROJECT_ROOT/$path" "$BACKUP_DIR/$path"
    echo "  $path"
    DELETE_COUNT=$((DELETE_COUNT + 1))
    # 删完后空了的文件夹一并删除
    dir="$(dirname -- "$path")"
    while [ "$dir" != "." ] && rmdir -- "$PROJECT_ROOT/$dir" 2>/dev/null; do
        dir="$(dirname -- "$dir")"
    done
done < "$TEMP_LIST/local.nul"

if [ "$DELETE_COUNT" -eq 0 ]; then
    echo "本地没有多余的工程文件"
else
    echo "共删除 $DELETE_COUNT 个文件，备份在：$BACKUP_DIR"
fi
echo

# ============================================================
# 确保本地不保留 .git
# ============================================================
if [ -e "$PROJECT_ROOT/.git" ]; then
    rm -rf -- "$PROJECT_ROOT/.git"
fi

echo "===================================="
echo "PULL SUCCESS"
echo "===================================="
echo "REMOTE BRANCH : $BRANCH"
echo "PROJECT ROOT  : $PROJECT_ROOT"
echo "===================================="

exit 0
}
