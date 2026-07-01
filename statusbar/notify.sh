#!/usr/bin/env bash
hook_payload="$(cat 2>/dev/null)"

read_hook_field() {
  printf '%s' "$hook_payload" | jq -r "$1 // empty" 2>/dev/null
}

banner_text_for_event() {
  local event="$1" message="$2"
  case "$event" in
    Notification) printf '%s' "${message:-Claude needs your attention}" ;;
    Stop)         printf '%s' "Turn complete" ;;
    *)            printf '%s' "${message:-Claude Code}" ;;
  esac
}

claude_terminal_device() {
  local device pid
  device="$(readlink /proc/1/fd/1 2>/dev/null)"
  case "$device" in /dev/pts/*) printf '%s' "$device"; return ;; esac
  for pid in $(pgrep -x claude 2>/dev/null); do
    device="$(readlink "/proc/$pid/fd/1" 2>/dev/null)"
    case "$device" in /dev/pts/*) printf '%s' "$device"; return ;; esac
  done
}

hook_event="$(read_hook_field '.hook_event_name')"
hook_message="$(read_hook_field '.message')"
banner_text="$(banner_text_for_event "$hook_event" "$hook_message")"
terminal_device="$(claude_terminal_device)"

[ -n "$terminal_device" ] && [ -w "$terminal_device" ] || exit 0

printf '\033]777;notify;Claude Code;%s\007' "$banner_text" > "$terminal_device"
exit 0
