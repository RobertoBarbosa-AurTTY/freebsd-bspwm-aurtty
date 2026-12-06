#!/usr/bin/env python3
"""
Animates the greeting figure like a GIF, pinned to the top of the terminal.

Usage: figura_anim.py <shell_pid> <tty> <frames_folder> <start_line>
- Sets the scrolling region (DECSTBM) below the figure: the rest of the terminal scrolls,
  the figure stays still at the top.
- Writes only the cells that changed (the stars), between \\e7/\\e8 (save/restore
  cursor and colors), in a single write(): it doesn't interleave with what the shell writes.
- Twinkles only until the 1st command: ble.sh's PREEXEC hook (_figura_stop) kills this
  process before the command writes; if there is no hook, it exits when it sees a command.
- Exits on its own when the shell closes.
"""
import glob
import os
import re
import signal
import sys
import time

shell_pid = int(sys.argv[1])
tty = sys.argv[2]
frames_dir = sys.argv[3]
top = int(sys.argv[4])          # line (1-based) where the figure starts

FPS_DELAY = 0.08   # ~12 frames/s
files = sorted(glob.glob(os.path.join(frames_dir, "*.ansi")))
frames = [open(f, encoding="utf-8").read().rstrip("\n").split("\n") for f in files]
if not frames:
    sys.exit()
nlines = len(frames[0])
reserved = top + nlines          # fixed lines: 1..top+nlines-1 (+1 blank line)

fd = os.open(tty, os.O_WRONLY | os.O_NOCTTY)

# each line becomes a list of cells (color codes + character)
CELL = re.compile(r"((?:\x1b\[[0-9;]*m)*)([^\x1b])")
# color codes at the end of the line (the \e[0m reset) have no character after them: if not
# stripped, findall would skip the ESC and draw "[0m" as text on the figure's right edge
FIM = re.compile(r"(?:\x1b\[[0-9;]*m)+$")
grids = [[CELL.findall(FIM.sub("", l)) for l in f] for f in frames]


def full(g):
    """Draws the whole figure (first frame and on redraw)."""
    return "".join(f"\x1b[{top + r};1H" + "".join(a + c for a, c in row) + "\x1b[0m"  # no \e[K: keeps the table of logs on the right
                   for r, row in enumerate(g))


def diff(a, b):
    """Only the cells that changed from a to b (the stars that twinkled)."""
    out = []
    for r, (ra, rb) in enumerate(zip(a, b)):
        for c, (ca, cb) in enumerate(zip(ra, rb)):
            if ca != cb:
                out.append(f"\x1b[{top + r};{c + 1}H\x1b[0m{cb[0]}{cb[1]}")
    return "".join(out) + ("\x1b[0m" if out else "")


n = len(grids)
fulls = [full(g) for g in grids]
diffs = [diff(grids[i], grids[(i + 1) % n]) for i in range(n)]   # diffs[i]: frame i -> i+1
running = True


def release(*_):
    global running
    running = False


# SIGTERM: dies immediately (default action); the shell (_figura_stop) is the one that restores scrolling
signal.signal(signal.SIGUSR1, release)
signal.signal(signal.SIGHUP, release)


def shell_at_prompt():
    """True if the terminal's foreground group is the shell itself (nothing running).
    No /proc: works on Linux and FreeBSD."""
    try:
        os.kill(shell_pid, 0)
        return os.tcgetpgrp(fd) == os.getpgid(shell_pid)
    except OSError:
        return None   # shell died


def write(s):
    try:
        os.write(fd, s.encode())
        return True
    except OSError:
        return False


i = 0
drawn = False        # whole figure already drawn (and scrolling region valid)?
last_size = None
while running:
    state = shell_at_prompt()
    if state is None:
        break
    try:
        cols, rows = os.get_terminal_size(fd)
    except OSError:
        break
    fits = cols >= 60 and rows >= reserved + 8
    if (cols, rows) != last_size:
        drawn = False            # resized: redraw everything and redo the scrolling region
        last_size = (cols, rows)
    if not state:
        break                    # a command ran: freeze (the shell hook has usually killed us already)
    elif fits:
        if not drawn:
            ok = write(f"\x1b7\x1b[{reserved + 1};{rows}r\x1b8\x1b7{fulls[i]}\x1b8")
            drawn = True
        elif diffs[i]:
            ok = write(f"\x1b7{diffs[i]}\x1b8")
        else:
            ok = True
        if not ok:
            break
        i = (i + 1) % n
    elif drawn:
        write("\x1b7\x1b[r\x1b8")      # small window: give back the full screen
        drawn = False
    time.sleep(FPS_DELAY)

# exit: restore scrolling to the full screen (only if the shell still exists)
if shell_at_prompt():
    write("\x1b7\x1b[r\x1b8")
