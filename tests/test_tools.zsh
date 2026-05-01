#!/usr/bin/env zsh
assert_eq() { local desc="$1" got="$2" expected="$3"; if [[ "$got" == "$expected" ]]; then print "PASS: $desc"; else print "FAIL: $desc\n  got: $got\n  expected: $expected"; fi }
assert_contains() { local desc="$1" haystack="$2" needle="$3"; if [[ "$haystack" == *"$needle"* ]]; then print "PASS: $desc"; else print "FAIL: $desc\n  '$needle' not found in output"; fi }
assert_file_exists() { local desc="$1" path="$2"; if [[ -f "$path" ]]; then print "PASS: $desc"; else print "FAIL: $desc\n  file not found: $path"; fi }

SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/../lib/tools.zsh"

__hai_confirm() { return 0 }

test_1_basic_new_file_creation() {
  local tmpdir target_path tool_input output written
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/basic.txt"
  tool_input=$(jq -n --arg path "$target_path" --arg content "hello world" '{path: $path, content: $content}')
  output="$(__hai_handle_tool_use "write_to_file" "$tool_input")"
  written="$(<"$target_path")"
  assert_contains "1. Basic new file creation output" "$output" "File written: $target_path"
  assert_file_exists "1. Basic new file creation file exists" "$target_path"
  assert_eq "1. Basic new file creation content" "$written" "hello world"
  rm -rf "$tmpdir"
}

test_2_overwrite_existing_file() {
  local tmpdir target_path tool_input output written
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/existing.txt"
  printf '%s' "old value" > "$target_path"
  tool_input=$(jq -n --arg path "$target_path" --arg content "new value" '{path: $path, content: $content}')
  output="$(__hai_handle_tool_use "write_to_file" "$tool_input")"
  written="$(<"$target_path")"
  assert_contains "2. Overwrite existing file output" "$output" "File written: $target_path"
  assert_eq "2. Overwrite existing file content" "$written" "new value"
  rm -rf "$tmpdir"
}

test_3_auto_create_nested_directories() {
  local tmpdir target_path tool_input output written
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/one/two/three/nested.txt"
  tool_input=$(jq -n --arg path "$target_path" --arg content "nested content" '{path: $path, content: $content}')
  output="$(__hai_handle_tool_use "write_to_file" "$tool_input")"
  written="$(<"$target_path")"
  assert_contains "3. Auto-create nested directories output" "$output" "File written: $target_path"
  assert_file_exists "3. Auto-create nested directories file exists" "$target_path"
  assert_eq "3. Auto-create nested directories content" "$written" "nested content"
  rm -rf "$tmpdir"
}

test_4_write_empty_content_creates_empty_file() {
  local tmpdir target_path tool_input output size
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/empty.txt"
  tool_input=$(jq -n --arg path "$target_path" --arg content "" '{path: $path, content: $content}')
  output="$(__hai_handle_tool_use "write_to_file" "$tool_input")"
  size="$(wc -c < "$target_path" | tr -d '[:space:]')"
  assert_contains "4. Write empty content output" "$output" "File written: $target_path"
  assert_file_exists "4. Write empty content file exists" "$target_path"
  assert_eq "4. Write empty content size" "$size" "0"
  rm -rf "$tmpdir"
}

test_5_write_korean_unicode_content() {
  local tmpdir target_path tool_input output written
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/unicode.txt"
  tool_input=$(jq -n --arg path "$target_path" --arg content "안녕하세요 세계" '{path: $path, content: $content}')
  output="$(__hai_handle_tool_use "write_to_file" "$tool_input")"
  written="$(<"$target_path")"
  assert_contains "5. Write Korean/unicode content output" "$output" "File written: $target_path"
  assert_eq "5. Write Korean/unicode content" "$written" "안녕하세요 세계"
  rm -rf "$tmpdir"
}

test_6_write_multiline_content() {
  local tmpdir target_path tool_input output written multiline
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/multiline.txt"
  multiline=$'line one\nline two\nline three'
  tool_input=$(jq -n --arg path "$target_path" --arg content "$multiline" '{path: $path, content: $content}')
  output="$(__hai_handle_tool_use "write_to_file" "$tool_input")"
  written="$(<"$target_path")"
  assert_contains "6. Write multiline content output" "$output" "File written: $target_path"
  assert_eq "6. Write multiline content" "$written" "$multiline"
  rm -rf "$tmpdir"
}

test_7_write_special_characters() {
  local tmpdir target_path tool_input output written special
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/special.txt"
  special=$'Dollar: $\nBang: !\nQuote: "\nMix: $HOME && echo "ok"'
  tool_input=$(jq -n --arg path "$target_path" --arg content "$special" '{path: $path, content: $content}')
  output="$(__hai_handle_tool_use "write_to_file" "$tool_input")"
  written="$(<"$target_path")"
  assert_contains "7. Write special chars output" "$output" "File written: $target_path"
  assert_eq "7. Write special chars content" "$written" "$special"
  rm -rf "$tmpdir"
}

test_8_list_existing_directory_non_recursive() {
  local tmpdir tool_input output has_nested
  tmpdir=$(mktemp -d)
  mkdir -p "$tmpdir/subdir"
  touch "$tmpdir/a.txt" "$tmpdir/b.txt" "$tmpdir/subdir/inner.txt"
  tool_input=$(jq -n --arg path "$tmpdir" '{path: $path}')
  output="$(__hai_handle_tool_use "list_files" "$tool_input")"
  has_nested="false"
  [[ "$output" == *"inner.txt"* ]] && has_nested="true"
  assert_contains "8. List existing directory non-recursive has a.txt" "$output" "a.txt"
  assert_contains "8. List existing directory non-recursive has b.txt" "$output" "b.txt"
  assert_eq "8. List existing directory non-recursive omits nested files" "$has_nested" "false"
  rm -rf "$tmpdir"
}

test_9_list_with_recursive_true_showing_nested_files() {
  local tmpdir tool_input output nested_file
  tmpdir=$(mktemp -d)
  mkdir -p "$tmpdir/alpha/beta"
  touch "$tmpdir/root.txt" "$tmpdir/alpha/beta/deep.txt"
  nested_file="$tmpdir/alpha/beta/deep.txt"
  tool_input=$(jq -n --arg path "$tmpdir" --argjson recursive true '{path: $path, recursive: $recursive}')
  output="$(__hai_handle_tool_use "list_files" "$tool_input")"
  assert_contains "9. Recursive list shows root file" "$output" "$tmpdir/root.txt"
  assert_contains "9. Recursive list shows nested file" "$output" "$nested_file"
  rm -rf "$tmpdir"
}

test_10_handle_empty_directory() {
  local tmpdir tool_input output
  tmpdir=$(mktemp -d)
  tool_input=$(jq -n --arg path "$tmpdir" '{path: $path}')
  output="$(__hai_handle_tool_use "list_files" "$tool_input")"
  assert_eq "10. Handle empty directory output" "$output" ""
  rm -rf "$tmpdir"
}

test_11_handle_non_existent_path() {
  local tmpdir missing_path tool_input output
  tmpdir=$(mktemp -d)
  missing_path="$tmpdir/missing"
  tool_input=$(jq -n --arg path "$missing_path" '{path: $path}')
  output="$(__hai_handle_tool_use "list_files" "$tool_input")"
  assert_eq "11. Handle non-existent path output" "$output" "Path not found: $missing_path"
  rm -rf "$tmpdir"
}

test_12_directory_with_mixed_files() {
  local tmpdir tool_input output
  tmpdir=$(mktemp -d)
  mkdir -p "$tmpdir/docs"
  touch "$tmpdir/report.md" "$tmpdir/image.png" "$tmpdir/docs/guide.txt"
  tool_input=$(jq -n --arg path "$tmpdir" '{path: $path}')
  output="$(__hai_handle_tool_use "list_files" "$tool_input")"
  assert_contains "12. Directory with mixed files has report" "$output" "report.md"
  assert_contains "12. Directory with mixed files has image" "$output" "image.png"
  assert_contains "12. Directory with mixed files has directory entry" "$output" "docs"
  rm -rf "$tmpdir"
}

test_13_list_including_dotfiles() {
  local tmpdir tool_input output dotfile
  tmpdir=$(mktemp -d)
  mkdir -p "$tmpdir/nested"
  touch "$tmpdir/.hidden" "$tmpdir/nested/.deep_hidden"
  dotfile="$tmpdir/nested/.deep_hidden"
  tool_input=$(jq -n --arg path "$tmpdir" --argjson recursive true '{path: $path, recursive: $recursive}')
  output="$(__hai_handle_tool_use "list_files" "$tool_input")"
  assert_contains "13. List including dotfiles shows top-level dotfile" "$output" "$tmpdir/.hidden"
  assert_contains "13. List including dotfiles shows nested dotfile" "$output" "$dotfile"
  rm -rf "$tmpdir"
}

test_14_read_existing_file() {
  local tmpdir target_path output
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/readme.txt"
  printf '%s' "read regression content" > "$target_path"
  output="$(__hai_handle_tool_use "read_file" "{\"path\":\"$target_path\"}")"
  assert_eq "14. Read existing file" "$output" "read regression content"
  rm -rf "$tmpdir"
}

test_15_handle_non_existent_file() {
  local tmpdir target_path output
  tmpdir=$(mktemp -d)
  target_path="$tmpdir/missing.txt"
  output="$(__hai_handle_tool_use "read_file" "{\"path\":\"$target_path\"}")"
  assert_eq "15. Handle non-existent file" "$output" "File not found: $target_path"
  rm -rf "$tmpdir"
}

test_1_basic_new_file_creation
test_2_overwrite_existing_file
test_3_auto_create_nested_directories
test_4_write_empty_content_creates_empty_file
test_5_write_korean_unicode_content
test_6_write_multiline_content
test_7_write_special_characters
test_8_list_existing_directory_non_recursive
test_9_list_with_recursive_true_showing_nested_files
test_10_handle_empty_directory
test_11_handle_non_existent_path
test_12_directory_with_mixed_files
test_13_list_including_dotfiles
test_14_read_existing_file
test_15_handle_non_existent_file
