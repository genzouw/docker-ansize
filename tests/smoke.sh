#!/usr/bin/env bash
#
# ビルドしたイメージで画像を変換し、出力の色を確かめる。
# .github/workflows/docker-image.yml から実行する。
#
# 使い方:
#   bash tests/smoke.sh <イメージ名>

set -euo pipefail

IMAGE="${1:?イメージ名を指定してください}"

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# 左半分が赤、右半分が青の 64x64 の PNG を作る。画像ファイルをリポジトリに置かないため。
python3 - "$work/in.png" <<'PY'
import struct
import sys
import zlib

size = 64
row = b"\0" + b"\xff\0\0" * (size // 2) + b"\0\0\xff" * (size // 2)


def chunk(tag, data):
    crc = zlib.crc32(tag + data)
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", crc)


with open(sys.argv[1], "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n")
    f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)))
    f.write(chunk(b"IDAT", zlib.compress(row * size)))
    f.write(chunk(b"IEND", b""))
PY

# README の例と同じく、画像を標準入力で渡す。変換に通信は要らないため --network none を足す。
docker run -i --rm --network none "$IMAGE" <"$work/in.png" >"$work/out.txt"

# docker-entrypoint.sh のパイプの終端が sed のため、変換に失敗しても終了コードは 0 になる。
# 赤 (196) と青 (21) の文字が出力にあることで判定する。
for color in 196 21; do
  if ! grep -qF $'\e[38;5;'"${color}m0" "$work/out.txt"; then
    echo "出力に色 ${color} がありません" >&2
    exit 1
  fi
done
echo "ok - 赤と青の文字を出力しました"
