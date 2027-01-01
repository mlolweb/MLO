#!/usr/bin/env bash
# MLO pre-release checks. Requires luac5.1 and luacheck on PATH.
# Same checks and exit codes locally and in CI. Run from any directory.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$ROOT"

if ! command -v luac5.1 >/dev/null 2>&1; then
  echo "luac5.1 is required (Lua 5.1)." >&2
  exit 127
fi
if ! command -v luacheck >/dev/null 2>&1; then
  echo "luacheck is required." >&2
  exit 127
fi

rc=0
take() {
  local code=$1
  if [[ "$rc" -eq 0 && "$code" -ne 0 ]]; then
    rc=$code
  fi
}

# --- Lua 5.1 syntax (every .lua file except dev/) ---
syntax_check() {
  local -a files=()
  local file
  while IFS= read -r -d '' file; do
    files+=("$file")
  done < <(find . -type f -name '*.lua' -not -path './.git/*' -not -path './dev/*' -print0)

  if [[ ${#files[@]} -eq 0 ]]; then
    echo "Lua 5.1 syntax: no files."
    return 0
  fi

  local failed=0
  for file in "${files[@]}"; do
    if ! luac5.1 -p "$file"; then
      failed=1
    fi
  done
  if [[ "$failed" -ne 0 ]]; then
    echo "Lua 5.1 syntax: failed." >&2
    return 1
  fi
  echo "Lua 5.1 syntax: ok (${#files[@]} files)."
}

# --- luacheck (.luacheckrc excludes libs/ and dev/) ---
luacheck_check() {
  local code=0
  luacheck . || code=$?
  # luacheck: 0 clean, 1 warnings only, 2+ errors. Warnings stay visible but do not fail CI.
  if [[ "$code" -eq 0 || "$code" -eq 1 ]]; then
    return 0
  fi
  return "$code"
}

# --- Retail-only APIs in any non-lib Lua, XML, or TOC file ---
retail_guard() {
  local pattern='(^|[^A-Za-z0-9_])C_Timer([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])Mixin\(|(^|[^A-Za-z0-9_])CreateFromMixins([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])SetColorTexture([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])BackdropTemplate|(^|[^A-Za-z0-9_])SetClipsChildren([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])C_Container([^A-Za-z0-9_]|$)|(^|[^A-Za-z0-9_])C_Item([^A-Za-z0-9_]|$)'
  local -a files=()
  local file hits
  while IFS= read -r -d '' file; do
    files+=("$file")
  done < <(find . -type f \( -name '*.lua' -o -name '*.xml' -o -name '*.toc' \) \
    -not -path './.git/*' -not -path '*/libs/*' -print0)

  if [[ ${#files[@]} -eq 0 ]]; then
    echo "Retail API guard: no source files."
    return 0
  fi

  hits=$(grep -n -E -H -e "$pattern" -- "${files[@]}" || true)
  if [[ -n "$hits" ]]; then
    echo "Retail-only API used outside libs/:" >&2
    echo "$hits" >&2
    return 1
  fi
  echo "Retail API guard: ok."
}

trim() {
  local s=$1
  s=${s#"${s%%[![:space:]]*}"}
  s=${s%"${s##*[![:space:]]}"}
  printf '%s' "$s"
}

# Resolve a WoW-relative path with exact directory-entry case.
# Prints the absolute path on success.
resolve_exact() {
  local base=$1 rel=$2 origin=$3
  rel=${rel//\\//}
  rel=$(trim "$rel")
  if [[ -z "$rel" ]]; then
    echo "$origin: empty path." >&2
    return 1
  fi
  if [[ "$rel" == /* || "$rel" == [A-Za-z]:* ]]; then
    echo "$origin: absolute path not allowed: $rel" >&2
    return 1
  fi

  local dir part name entry found ci
  if [[ ! -d "$base" ]]; then
    echo "$origin: missing directory while resolving $rel" >&2
    return 1
  fi
  dir=$(cd "$base" && pwd)
  local -a parts=()
  IFS='/' read -r -a parts <<< "$rel"
  for part in "${parts[@]}"; do
    [[ -z "$part" || "$part" == "." ]] && continue
    if [[ "$part" == ".." ]]; then
      dir=$(dirname "$dir")
      case "$dir/" in
        "$ROOT"/*|"$ROOT/") ;;
        *)
          echo "$origin: path escapes the addon directory: $rel" >&2
          return 1
          ;;
      esac
      continue
    fi
    if [[ ! -d "$dir" ]]; then
      echo "$origin: missing directory while resolving $rel" >&2
      return 1
    fi
    found=0
    ci=""
    local nullglob_was=0
    shopt -q nullglob && nullglob_was=1
    shopt -s nullglob
    for entry in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
      name=$(basename "$entry")
      if [[ "$name" == "$part" ]]; then
        found=1
        break
      fi
      if [[ "${name,,}" == "${part,,}" ]]; then
        ci=$name
      fi
    done
    if [[ "$nullglob_was" -eq 0 ]]; then
      shopt -u nullglob
    fi
    if [[ "$found" -eq 0 ]]; then
      if [[ -n "$ci" ]]; then
        echo "$origin: case mismatch for '$part' (directory has '$ci') in $rel" >&2
      else
        echo "$origin: missing $rel" >&2
      fi
      return 1
    fi
    dir=$dir/$part
  done

  case "$dir/" in
    "$ROOT"/*) ;;
    *)
      echo "$origin: path escapes the addon directory: $rel" >&2
      return 1
      ;;
  esac
  if [[ ! -f "$dir" ]]; then
    echo "$origin: not a file: $rel" >&2
    return 1
  fi
  printf '%s\n' "$dir"
}

strip_xml_comments() {
  awk '
    BEGIN { in_comment = 0 }
    {
      line = $0
      while (1) {
        if (in_comment) {
          end_at = index(line, "-->")
          if (end_at == 0) {
            print ""
            break
          }
          line = substr(line, end_at + 3)
          in_comment = 0
        } else {
          start_at = index(line, "<!--")
          if (start_at == 0) {
            print line
            break
          }
          printf "%s", substr(line, 1, start_at - 1)
          line = substr(line, start_at + 4)
          in_comment = 1
        }
      }
    }
  ' "$1"
}

declare -A SEEN_XML=()

check_xml_refs() {
  local xml=$1
  local key=$xml
  if [[ -n "${SEEN_XML[$key]:-}" ]]; then
    return 0
  fi
  SEEN_XML[$key]=1

  local stripped tag rest ref resolved lower origin status=0
  local tag_re='<(Script|Include)[[:space:]][^>]*>'
  local file_dq_re='file[[:space:]]*=[[:space:]]*"([^"]+)"'
  local file_sq_re="file[[:space:]]*=[[:space:]]*'([^']+)'"
  stripped=$(strip_xml_comments "$xml" | tr '\n' ' ')
  rest=$stripped
  origin=${xml#"$ROOT"/}
  while [[ "$rest" =~ $tag_re ]]; do
    tag=${BASH_REMATCH[0]}
    rest=${rest#*"$tag"}
    ref=""
    if [[ "$tag" =~ $file_dq_re ]]; then
      ref=${BASH_REMATCH[1]}
    elif [[ "$tag" =~ $file_sq_re ]]; then
      ref=${BASH_REMATCH[1]}
    else
      continue
    fi
    if ! resolved=$(resolve_exact "$(dirname "$xml")" "$ref" "$origin"); then
      status=1
      continue
    fi
    lower=${resolved,,}
    if [[ "$lower" == *.xml ]]; then
      check_xml_refs "$resolved" || status=1
    fi
  done
  return "$status"
}

check_one_toc() {
  local toc=$1
  local base origin status=0 line trimmed interface_ok=0 resolved
  base=$(dirname "$toc")
  origin=${toc#"$ROOT"/}
  SEEN_XML=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    trimmed=$(trim "$line")
    [[ -z "$trimmed" ]] && continue
    if [[ "$trimmed" =~ ^##[[:space:]]+Interface:[[:space:]]*30300[[:space:]]*$ ]]; then
      interface_ok=1
    fi
    [[ "$trimmed" == \#* ]] && continue
    if ! resolved=$(resolve_exact "$base" "$trimmed" "$origin"); then
      status=1
      continue
    fi
    if [[ "${resolved,,}" == *.xml ]]; then
      check_xml_refs "$resolved" || status=1
    fi
  done < "$toc"

  if [[ "$interface_ok" -ne 1 ]]; then
    echo "$origin must contain '## Interface: 30300'." >&2
    status=1
  fi
  return "$status"
}

toc_check() {
  local -a tocs=()
  local toc status=0
  while IFS= read -r -d '' toc; do
    tocs+=("$toc")
  done < <(find . -type f -name '*.toc' -not -path './.git/*' -print0)

  if [[ ${#tocs[@]} -eq 0 ]]; then
    echo "TOC: no .toc files found." >&2
    return 1
  fi

  for toc in "${tocs[@]}"; do
    check_one_toc "$toc" || status=1
  done
  if [[ "$status" -eq 0 ]]; then
    echo "TOC: ok (${#tocs[@]} files)."
  else
    echo "TOC: failed." >&2
  fi
  return "$status"
}

syntax_check || take $?
luacheck_check || take $?
retail_guard || take $?
toc_check || take $?

if [[ "$rc" -eq 0 ]]; then
  echo "All checks passed."
fi
exit "$rc"
