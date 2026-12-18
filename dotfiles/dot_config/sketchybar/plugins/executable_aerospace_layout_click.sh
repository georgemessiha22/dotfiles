#!/usr/bin/env bash

layout="$(aerospace list-windows --focused --format '%{window-layout}' 2>/dev/null | head -n 1 || true)"
if [ -z "$layout" ]; then
  layout="$(aerospace list-workspaces --focused --format '%{workspace-root-container-layout}' 2>/dev/null | head -n 1 || true)"
fi

case "$layout" in
  *accordion*)
    aerospace layout floating
    sketchybar --set aerospace_layout label=""
    ;;
  floating)
    aerospace layout tiles
    sketchybar --set aerospace_layout label=""
    ;;
  *)
    aerospace layout accordion
    sketchybar --set aerospace_layout label="﯅"
    ;;
esac
