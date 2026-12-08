"""Re-apply the local data-URI video patch to the mlx_vlm uv tool install.

Why: Hermes video_analyze sends videos as base64 data URIs ("data:video/mp4;..."),
but mlx_vlm's load_video feeds the string straight to cv2.VideoCapture, which
only understands real file paths / http URLs. Upstream through 0.8.4 still
lacks a data-URI branch, so videos 500 with "Cannot open video: data:...".
This patch decodes the URI to a temp file and removes it on success.

Run after ANY `uv tool install/upgrade mlx-vlm` on the mac mini. Idempotent:

    python3 ~/.dotfiles/hosts/mac-mini/vision-proxy/patches/mlx_vlm_video_data_uri.py
"""

import sys
from pathlib import Path

MARKER = "LOCAL PATCH (Hermes video_analyze"

ANCHOR = '''    if video_path.startswith("file://"):
        video_path = video_path[7:]

    cap = cv2.VideoCapture(video_path)'''

PATCH = '''    if video_path.startswith("file://"):
        video_path = video_path[7:]

    # LOCAL PATCH (Hermes video_analyze, 2026-12-08): the Hermes tool sends
    # videos as base64 data URIs; cv2.VideoCapture cannot consume them.
    # Upstream (incl. 0.8.4) still lacks this, so decode to a temp file.
    # Re-apply after any `uv tool install mlx-vlm==...` with
    # ~/.dotfiles/hosts/mac-mini/vision-proxy/patches/mlx_vlm_video_data_uri.py
    if video_path.startswith("data:video/"):
        import base64 as _b64
        import os as _os
        import tempfile as _tempfile

        _prefix, _sep, _encoded = video_path.partition(",")
        if _sep != "," or ";base64" not in _prefix:
            raise ValueError(
                "Cannot open video: data URI must use ;base64 encoding"
            )
        _mime = _prefix[len("data:video/") :].split(";", 1)[0] or "mp4"
        _fd, _tmpname = _tempfile.mkstemp(suffix="." + _mime)
        _os.close(_fd)
        with open(_tmpname, "wb") as _f:
            _f.write(_b64.b64decode(_encoded))
        video_path = _tmpname  # leaks on abort; /tmp grooming is acceptable

    cap = cv2.VideoCapture(video_path)'''

RET_OLD = '''        width=int(video_np.shape[3]),
        duration=total_frames / video_fps,
    )
    return video_np, metadata'''

RET_NEW = '''        width=int(video_np.shape[3]),
        duration=total_frames / video_fps,
    )
    try:  # LOCAL PATCH cleanup: remove the data-URI temp file on success
        _os.unlink(_tmpname)
    except (NameError, OSError):
        pass
    return video_np, metadata'''


def find_utils() -> Path:
    server_bin = Path.home() / ".local/bin/mlx_vlm.server"
    if not server_bin.exists():
        sys.exit("mlx_vlm.server not found; is the uv tool installed?")
    real = server_bin.resolve()
    # <tool-env>/bin/mlx_vlm.server -> <tool-env>/lib/python3.X/site-packages/...
    for candidate in sorted(
        (real.parent.parent / "lib").glob("python3.*/site-packages/mlx_vlm/utils.py"),
        reverse=True,
    ):
        if candidate.exists():
            return candidate
    sys.exit(f"no mlx_vlm/utils.py under {real.parent.parent}/lib")


def main() -> None:
    path = find_utils()
    src = path.read_text()
    if MARKER in src:
        print(f"already patched: {path}")
        return
    if src.count(ANCHOR) != 1:
        sys.exit("load_video anchor not found (upstream format changed?)")
    if src.count(RET_OLD) != 1:
        sys.exit("load_video return anchor not found (upstream format changed?)")
    src = src.replace(ANCHOR, PATCH).replace(RET_OLD, RET_NEW)
    path.write_text(src)
    print(f"patched: {path}")


if __name__ == "__main__":
    main()
